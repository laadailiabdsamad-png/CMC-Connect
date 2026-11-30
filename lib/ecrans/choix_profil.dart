import 'package:material_ui/material_ui.dart';

import '../donnees/authentification.dart';
import '../etat/session.dart';
import '../modeles/compte.dart';
import '../theme/cmc_theme.dart';
import '../widgets/message_planning.dart';
import '../widgets/surfaces.dart';

class ChoixProfil extends StatelessWidget {
  const ChoixProfil({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    final texte = Theme.of(context).textTheme;
    final doux = context.cmc.texteDoux;
    return FondCmc(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            children: [
              const _Logos(),
              const SizedBox(height: 28),
              Text('CMC Connect', style: texte.headlineMedium),
              const SizedBox(height: 4),
              Text(
                'Choisissez un compte de démonstration. '
                'Les personnes et les groupes sont fictifs.',
                style: texte.bodyLarge?.copyWith(color: doux),
              ),
              if (session.authentification.serveur case final serveur?) ...[
                const SizedBox(height: 8),
                Text(
                  'Données partagées · serveur $serveur',
                  style: texte.bodyMedium?.copyWith(color: doux),
                ),
              ],
              const SizedBox(height: 20),
              if (session.sessionExpiree)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Votre session a expiré : reconnectez-vous.',
                    style: texte.titleMedium,
                  ),
                ),
              if (session.erreur)
                session.surServeur
                    ? _ServeurInjoignable(onReessayer: session.demarrer)
                    : MessagePlanning(
                        erreur: true,
                        onReessayer: session.demarrer,
                      ),
              for (final profil in session.profils)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SurfaceCmc(
                    onTap: () => session.surServeur
                        ? showDialog<void>(
                            context: context,
                            builder: (_) =>
                                _Connexion(session: session, profil: profil),
                          )
                        : session.choisir(profil),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(profil.nom, style: texte.titleLarge),
                                Text(switch (profil) {
                                  Stagiaire() => 'Groupe ${profil.groupe}',
                                  ChefPole() => 'Chef de pôle',
                                  Formateur() => 'Formateur',
                                  Gestionnaire() => 'Gestionnaire',
                                }, style: texte.titleMedium),
                                const SizedBox(height: 4),
                                Text(
                                  switch (profil) {
                                    Stagiaire() => profil.filiere,
                                    Formateur() =>
                                      profil.affectations
                                          .map((a) => a.module)
                                          .toSet()
                                          .join(', '),
                                    ChefPole() =>
                                      'Planning des groupes du pôle ${profil.pole}',
                                    Gestionnaire() =>
                                      'Demandes de documents des stagiaires',
                                  },
                                  style: texte.bodyMedium?.copyWith(
                                    color: doux,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ServeurInjoignable extends StatelessWidget {
  const _ServeurInjoignable({required this.onReessayer});

  final VoidCallback onReessayer;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: SurfaceCmc(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Le serveur ne répond pas.',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Vérifiez que l’API est démarrée et que le téléphone est sur le '
              'même Wi-Fi que l’ordinateur.',
              style: TextStyle(color: context.cmc.texteDoux),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: onReessayer,
              child: const Text('Réessayer'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Mot de passe du compte choisi, vérifié par le serveur.
class _Connexion extends StatefulWidget {
  const _Connexion({required this.session, required this.profil});

  final Session session;
  final Compte profil;

  @override
  State<_Connexion> createState() => _ConnexionState();
}

class _ConnexionState extends State<_Connexion> {
  final _motDePasse = TextEditingController();
  bool _enCours = false;
  String? _probleme;

  @override
  void dispose() {
    _motDePasse.dispose();
    super.dispose();
  }

  Future<void> _connecter() async {
    if (_enCours) return;
    if (_motDePasse.text.isEmpty) {
      setState(() => _probleme = 'Saisissez le mot de passe.');
      return;
    }
    setState(() {
      _enCours = true;
      _probleme = null;
    });
    final navigateur = Navigator.of(context);
    try {
      await widget.session.connecter(widget.profil, _motDePasse.text);
      navigateur.pop();
      return;
    } on ConnexionRefusee catch (refus) {
      _probleme = refus.message;
    } on Object {
      _probleme =
          'La connexion a échoué : le serveur est injoignable. Votre saisie '
          'est conservée, réessayez.';
    }
    if (mounted) setState(() => _enCours = false);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.profil.nom),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _motDePasse,
          autofocus: true,
          obscureText: true,
          enabled: !_enCours,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _connecter(),
          decoration: InputDecoration(
            labelText: 'Mot de passe',
            errorText: _probleme,
            errorMaxLines: 4,
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: _enCours ? null : () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: _enCours ? null : _connecter,
        child: Text(_enCours ? 'Connexion…' : 'Se connecter'),
      ),
    ],
  );
}

/// Les logos gardent un fond blanc : leur gris disparaîtrait en mode sombre.
class _Logos extends StatelessWidget {
  const _Logos();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 20,
        runSpacing: 12,
        children: [
          Image.asset(
            'assets/logos/logo_cmc.png',
            height: 92,
            semanticLabel: 'Cités des Métiers et des Compétences',
          ),
          // Le fichier fourni fait 139 × 118 pixels : affiché plus grand, il
          // deviendrait flou sur un écran comme celui du S23+.
          Image.asset(
            'assets/logos/logo_ofppt.png',
            height: 56,
            semanticLabel: 'OFPPT, la voie de l’avenir',
          ),
        ],
      ),
    ),
  );
}
