import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException, HttpException;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../modeles/travaux.dart';

/// Le serveur ne répond pas : Wi-Fi coupé, adresse erronée, API arrêtée.
/// Rien n'a été enregistré, ou on ne peut pas le savoir : l'écran garde la
/// saisie et propose de réessayer.
class ServeurInjoignable implements Exception {
  const ServeurInjoignable();

  @override
  String toString() => 'Le serveur est injoignable.';
}

/// La session a expiré ou a été fermée : il faut se reconnecter.
class SessionExpiree implements Exception {
  const SessionExpiree();
}

/// Le serveur a refusé : formulaire incomplet, conflit, droit insuffisant.
class RefusServeur implements Exception {
  const RefusServeur(this.problemes, {this.statut = 422});

  final List<({String message, String? champ})> problemes;
  final int statut;

  String get message => problemes.map((p) => p.message).join(' ');

  @override
  String toString() => message;
}

/// Erreur imprévue du serveur (500) : rien n'a été modifié.
class ErreurServeur implements Exception {
  const ErreurServeur(this.statut);
  final int statut;
}

/// Où l'appareil garde le jeton de sa session.
abstract interface class StockageJeton {
  Future<String?> lire();
  Future<void> ecrire(String? jeton);
}

class JetonAppareil implements StockageJeton {
  final _prefs = SharedPreferencesAsync();
  static const _cle = 'api.jeton';

  @override
  Future<String?> lire() => _prefs.getString(_cle);

  @override
  Future<void> ecrire(String? jeton) =>
      jeton == null ? _prefs.remove(_cle) : _prefs.setString(_cle, jeton);
}

class JetonMemoire implements StockageJeton {
  String? jeton;

  @override
  Future<String?> lire() async => jeton;

  @override
  Future<void> ecrire(String? valeur) async => jeton = valeur;
}

/// Accès à l'API PHP. Le jeton de session accompagne chaque requête : le
/// serveur en déduit le compte, son rôle et son groupe.
class ClientApi {
  ClientApi({
    required String url,
    http.Client? client,
    StockageJeton? jetons,
    this.delai = const Duration(seconds: 15),
    this.delaiEnvoi = const Duration(seconds: 90),
  }) : base = Uri.parse(url.endsWith('/') ? url : '$url/'),
       _client = client ?? http.Client(),
       _jetons = jetons ?? JetonAppareil();

  final Uri base;
  final http.Client _client;
  final StockageJeton _jetons;
  final Duration delai;

  /// Envoi de fichiers : plus long sur un Wi-Fi lent.
  final Duration delaiEnvoi;

  String? _jeton;
  bool _jetonLu = false;

  /// Adresse affichée, par exemple « 192.168.1.2:8000 ».
  String get adresse => base.hasPort ? '${base.host}:${base.port}' : base.host;

  Future<String?> jeton() async {
    if (!_jetonLu) {
      _jeton = await _jetons.lire();
      _jetonLu = true;
    }
    return _jeton;
  }

  Future<void> retenirJeton(String? jeton) async {
    _jeton = jeton;
    _jetonLu = true;
    await _jetons.ecrire(jeton);
  }

  Uri _uri(String chemin, [Map<String, String>? parametres]) {
    final relatif = chemin.startsWith('/') ? chemin.substring(1) : chemin;
    final uri = base.resolve(relatif);
    return parametres == null ? uri : uri.replace(queryParameters: parametres);
  }

  Future<Map<String, String>> _entetes({bool json = false}) async {
    final j = await jeton();
    return {
      'Accept': 'application/json',
      if (json) 'Content-Type': 'application/json; charset=utf-8',
      if (j != null) 'Authorization': 'Bearer $j',
    };
  }

  Future<http.Response> _attendre(
    Future<http.Response> requete,
    Duration limite,
  ) async {
    try {
      return await requete.timeout(limite);
    } on TimeoutException {
      throw const ServeurInjoignable();
    } on SocketException {
      throw const ServeurInjoignable();
    } on HttpException {
      throw const ServeurInjoignable();
    } on http.ClientException {
      throw const ServeurInjoignable();
    }
  }

  Object? _lire(http.Response r) {
    Object? json;
    try {
      json = r.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      json = null;
    }
    if (r.statusCode >= 200 && r.statusCode < 300) return json;
    if (r.statusCode == 401) throw const SessionExpiree();
    if (json is Map && json['erreur'] == 'refus') {
      throw RefusServeur([
        for (final p in json['problemes'] as List)
          (
            message: (p as Map)['message'] as String,
            champ: p['champ'] as String?,
          ),
      ], statut: r.statusCode);
    }
    if (json is Map && json['message'] is String && r.statusCode < 500) {
      throw RefusServeur([
        (message: json['message'] as String, champ: null),
      ], statut: r.statusCode);
    }
    throw ErreurServeur(r.statusCode);
  }

  Future<Object?> lire(
    String chemin, [
    Map<String, String>? parametres,
  ]) async => _lire(
    await _attendre(
      _client.get(_uri(chemin, parametres), headers: await _entetes()),
      delai,
    ),
  );

  Future<Object?> envoyer(
    String methode,
    String chemin, [
    Object? corps,
  ]) async {
    final requete = http.Request(methode, _uri(chemin))
      ..headers.addAll(await _entetes(json: true))
      ..body = jsonEncode(corps ?? const {});
    return _lire(
      await _attendre(
        _client.send(requete).then(http.Response.fromStream),
        delai,
      ),
    );
  }

  /// Formulaire avec un fichier facultatif, envoyé en une seule requête : le
  /// serveur enregistre tout, ou rien.
  Future<Object?> envoyerFormulaire(
    String chemin,
    Map<String, String> champs, {
    FichierChoisi? fichier,
  }) async {
    final requete = http.MultipartRequest('POST', _uri(chemin))
      ..headers.addAll(await _entetes())
      ..fields.addAll(champs);
    if (fichier != null) {
      requete.files.add(
        http.MultipartFile.fromBytes(
          'fichier',
          fichier.octets,
          filename: fichier.nom,
        ),
      );
    }
    return _lire(
      await _attendre(
        _client.send(requete).then(http.Response.fromStream),
        delaiEnvoi,
      ),
    );
  }

  /// Contenu d'un fichier, après contrôle des droits par le serveur.
  Future<Uint8List> telecharger(String chemin) async {
    final r = await _attendre(
      _client.get(_uri(chemin), headers: await _entetes()),
      delaiEnvoi,
    );
    if (r.statusCode == 200) return r.bodyBytes;
    _lire(r);
    throw ErreurServeur(r.statusCode);
  }
}
