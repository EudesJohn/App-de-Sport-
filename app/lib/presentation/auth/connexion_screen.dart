/// Connexion et inscription (écran d'entrée de l'application).
///
/// Un seul écran, deux modes : « Se connecter » et « Créer mon compte ». Le
/// mode découverte reste proposé pour essayer l'application sans serveur.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/auth/service_auth.dart';
import '../theme/app_theme.dart';
import 'auth_providers.dart';

class ConnexionScreen extends ConsumerStatefulWidget {
  const ConnexionScreen({super.key});

  @override
  ConsumerState<ConnexionScreen> createState() => _ConnexionScreenState();
}

class _ConnexionScreenState extends ConsumerState<ConnexionScreen> {
  final _email = TextEditingController();
  final _motDePasse = TextEditingController();
  final _nom = TextEditingController();
  final _formulaire = GlobalKey<FormState>();

  bool _inscription = false;
  bool _obscur = true;
  bool _enCours = false;
  String? _erreur;
  String? _succes;

  @override
  void dispose() {
    _email.dispose();
    _motDePasse.dispose();
    _nom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reel = ref.watch(modeReelProvider);

    // En mode non configuré, montrer un accueil de découverte explicite plutôt
    // qu'un faux formulaire de connexion qui ne peut pas authentifier.
    if (!reel) return _ecranDecouverte(context);

    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: _FondChaleureux()),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
              children: [
                const _Marque(compact: true),
                const SizedBox(height: 28),
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: CouleursNutriSnap.texte.withValues(alpha: 0.12),
                        blurRadius: 30,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Form(
                    key: _formulaire,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Onglets(
                          inscription: _inscription,
                          onChange: (valeur) => setState(() {
                            _inscription = valeur;
                            _erreur = null;
                            _succes = null;
                          }),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          _inscription
                              ? 'Bienvenue chez toi.'
                              : 'Content de te revoir.',
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _inscription
                              ? 'Quelques secondes suffisent pour commencer à suivre ce que tu manges.'
                              : 'Connecte-toi pour retrouver ton journal, tes vivres et ton objectif.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: CouleursNutriSnap.texteSecondaire,
                          ),
                        ),
                        const SizedBox(height: 20),
                        if (_inscription) ...[
                          TextFormField(
                            controller: _nom,
                            textInputAction: TextInputAction.next,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Ton prénom',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                            validator: (valeur) => (valeur ?? '').trim().isEmpty
                                ? 'Indique ton prénom.'
                                : null,
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'E-mail',
                            prefixIcon: Icon(Icons.alternate_email),
                          ),
                          validator: (valeur) {
                            final email = (valeur ?? '').trim();
                            if (email.isEmpty) return 'Indique ton e-mail.';
                            if (!email.contains('@') || !email.contains('.')) {
                              return 'Adresse e-mail invalide.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _motDePasse,
                          obscureText: _obscur,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _valider(),
                          decoration: InputDecoration(
                            labelText: 'Mot de passe',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: _obscur ? 'Afficher' : 'Masquer',
                              icon: Icon(
                                _obscur
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                              onPressed: () =>
                                  setState(() => _obscur = !_obscur),
                            ),
                          ),
                          validator: (valeur) {
                            final motDePasse = valeur ?? '';
                            if (!_inscription) {
                              return motDePasse.isEmpty
                                  ? 'Indique ton mot de passe.'
                                  : null;
                            }
                            if (motDePasse.length < 12) {
                              return 'Au moins 12 caractères.';
                            }
                            if (!RegExp(r'[A-Z]').hasMatch(motDePasse) ||
                                !RegExp(r'[a-z]').hasMatch(motDePasse) ||
                                !RegExp(r'\d').hasMatch(motDePasse)) {
                              return 'Ajoute une majuscule, une minuscule et un chiffre.';
                            }
                            return null;
                          },
                        ),
                        if (!_inscription)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _enCours ? null : _recupererMotDePasse,
                              child: const Text('Mot de passe oublié ?'),
                            ),
                          ),
                        if (!reel) ...[
                          const SizedBox(height: 12),
                          const _Bandeau(
                            icone: Icons.cloud_off_outlined,
                            texte:
                                'La connexion sécurisée sera disponible dès que le serveur NutriSnap sera configuré. Le mode découverte reste accessible.',
                            couleur: CouleursNutriSnap.orangePale,
                          ),
                        ],
                        if (_erreur != null) ...[
                          const SizedBox(height: 12),
                          _Bandeau(
                            icone: Icons.error_outline,
                            texte: _erreur!,
                            couleur: const Color(0xFFF9DEDC),
                          ),
                        ],
                        if (_succes != null) ...[
                          const SizedBox(height: 12),
                          _Bandeau(
                            icone: Icons.mark_email_read_outlined,
                            texte: _succes!,
                            couleur: CouleursNutriSnap.vertPale,
                          ),
                        ],
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _enCours || !reel ? null : _valider,
                            child: _enCours
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    _inscription
                                        ? 'Créer mon compte'
                                        : 'Se connecter',
                                  ),
                          ),
                        ),
                        if (googleAuthActive) ...[
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              const Expanded(child: Divider()),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: Text(
                                  'ou',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: CouleursNutriSnap.texteSecondaire,
                                  ),
                                ),
                              ),
                              const Expanded(child: Divider()),
                            ],
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _enCours || !reel ? null : _google,
                              icon: Container(
                                width: 22,
                                height: 22,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: const Color(0xFFE3E3E3),
                                  ),
                                ),
                                child: const Text(
                                  'G',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                    color: Color(0xFF4285F4),
                                  ),
                                ),
                              ),
                              label: const Text('Continuer avec Google'),
                            ),
                          ),
                        ],
                        if (reel) const SizedBox(height: 8),
                        if (reel)
                          Center(
                            child: TextButton(
                              onPressed: _enCours || !reel
                                  ? null
                                  : () => setState(() {
                                      _inscription = !_inscription;
                                      _erreur = null;
                                      _succes = null;
                                    }),
                              child: Text(
                                _inscription
                                    ? 'J\'ai déjà un compte'
                                    : 'Je n\'ai pas encore de compte',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Center(
                  child: TextButton.icon(
                    onPressed: _enCours ? null : _decouvrir,
                    icon: const Icon(
                      Icons.explore_outlined,
                      color: Colors.white,
                    ),
                    label: const Text(
                      'Découvrir sans compte',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    reel
                        ? 'Tes données sont liées à ton compte.'
                        : 'Mode découverte : rien ne quitte ce téléphone.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white.withValues(alpha: 0.94),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _valider() async {
    if (!(_formulaire.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _enCours = true;
      _erreur = null;
      _succes = null;
    });

    try {
      final notifier = ref.read(sessionProvider.notifier);
      if (_inscription) {
        await notifier.inscription(
          email: _email.text,
          motDePasse: _motDePasse.text,
          nom: _nom.text,
        );
      } else {
        await notifier.connexion(
          email: _email.text,
          motDePasse: _motDePasse.text,
        );
      }
    } on EchecAuth catch (erreur) {
      if (!mounted) return;
      final message = erreur.message.toLowerCase();
      final attente =
          message.contains('confirme') || message.contains('confirmation');
      setState(() {
        if (attente) {
          _succes = erreur.message;
          _inscription = false;
        } else {
          _erreur = erreur.message;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _erreur = 'Connexion impossible. Vérifie ton réseau.');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Widget _ecranDecouverte(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: _FondChaleureux()),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _Marque(),
                      const SizedBox(height: 28),
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: [
                            BoxShadow(
                              color: CouleursNutriSnap.texte.withValues(
                                alpha: 0.12,
                              ),
                              blurRadius: 30,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Ton assiette, à ta façon.',
                              style: theme.textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Découvre les plats, les portions et les idées repas de chez toi. Tes données restent sur cet appareil.',
                              style: theme.textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 18),
                            const _AvantageDecouverte(
                              icone: Icons.restaurant_menu,
                              texte: 'Des aliments et recettes de la région',
                            ),
                            const _AvantageDecouverte(
                              icone: Icons.ramen_dining_outlined,
                              texte:
                                  'Des portions simples : bol, louche, cuillère',
                            ),
                            const _AvantageDecouverte(
                              icone: Icons.lock_outline,
                              texte: 'Fonctionne hors ligne, sans compte',
                            ),
                            const SizedBox(height: 20),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: _enCours ? null : _decouvrir,
                                icon: _enCours
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.arrow_forward_rounded),
                                label: const Text('Découvrir NutriSnap'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'La connexion et les achats restent désactivés tant que le serveur sécurisé n’est pas configuré.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _google() async {
    setState(() {
      _enCours = true;
      _erreur = null;
      _succes = null;
    });
    try {
      await ref.read(sessionProvider.notifier).connexionGoogle();
    } on EchecAuth catch (erreur) {
      if (mounted) setState(() => _erreur = erreur.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _erreur = 'Connexion Google impossible. Vérifie ton réseau.',
        );
      }
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _recupererMotDePasse() async {
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _erreur = 'Indique ton e-mail pour recevoir le lien.');
      return;
    }
    setState(() {
      _enCours = true;
      _erreur = null;
      _succes = null;
    });
    try {
      await ref.read(sessionProvider.notifier).motDePasseOublie(email);
      if (mounted) {
        setState(() {
          _succes =
              'Si ce compte existe, un lien sécurisé vient d’être envoyé.';
        });
      }
    } on EchecAuth catch (erreur) {
      if (mounted) setState(() => _erreur = erreur.message);
    } catch (_) {
      if (mounted) {
        setState(() => _erreur = 'Impossible d’envoyer le lien. Réessaie.');
      }
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _decouvrir() async {
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      await ref.read(sessionProvider.notifier).continuerSansCompte();
    } on EchecAuth catch (erreur) {
      if (mounted) setState(() => _erreur = erreur.message);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }
}

class _AvantageDecouverte extends StatelessWidget {
  const _AvantageDecouverte({required this.icone, required this.texte});

  final IconData icone;
  final String texte;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Icon(icone, size: 20, color: CouleursNutriSnap.vertLogo),
        const SizedBox(width: 10),
        Expanded(
          child: Text(texte, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    ),
  );
}

class _FondChaleureux extends StatelessWidget {
  const _FondChaleureux();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            CouleursNutriSnap.vertSombre,
            CouleursNutriSnap.vertLogo,
            CouleursNutriSnap.vertVif,
          ],
        ),
      ),
      child: CustomPaint(painter: _CerclesDecoratifs()),
    );
  }
}

class _CerclesDecoratifs extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final pinceau = Paint()..color = Colors.white.withValues(alpha: 0.08);
    canvas.drawCircle(Offset(size.width * 0.9, 60), 120, pinceau);
    canvas.drawCircle(
      Offset(size.width * 0.05, size.height * 0.55),
      90,
      pinceau,
    );
    pinceau.color = CouleursNutriSnap.orangeLogo.withValues(alpha: 0.22);
    canvas.drawCircle(
      Offset(size.width * 0.75, size.height * 0.9),
      160,
      pinceau,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Marque extends StatelessWidget {
  const _Marque({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.asset(
                  'assets/brand/logo.png',
                  fit: BoxFit.contain,
                  semanticLabel: 'Logo NutriSnap',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              'NutriSnap',
              style: theme.textTheme.headlineMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          'Mange local.\nVis mieux.',
          style: theme.textTheme.displaySmall?.copyWith(
            color: Colors.white,
            height: 1.05,
            fontSize: compact ? 32 : null,
          ),
        ),
        if (!compact) ...[
          const SizedBox(height: 10),
          Text(
            'Louches, bols, cuillères : les portions de chez toi, pas une balance.',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: Colors.white.withValues(alpha: 0.94),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const [
              _Etiquette(icone: Icons.public, texte: 'Afrique de l\'Ouest'),
              _Etiquette(icone: Icons.wifi_off, texte: 'Hors ligne'),
              _Etiquette(
                icone: Icons.photo_camera_outlined,
                texte: 'Scan d\'assiette',
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Etiquette extends StatelessWidget {
  const _Etiquette({required this.icone, required this.texte});

  final IconData icone;
  final String texte;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: CouleursNutriSnap.vertSombre.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            texte,
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _Onglets extends StatelessWidget {
  const _Onglets({required this.inscription, required this.onChange});

  final bool inscription;
  final ValueChanged<bool> onChange;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: CouleursNutriSnap.vertPale,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        children: [
          _Onglet(
            texte: 'Connexion',
            actif: !inscription,
            onTap: () => onChange(false),
          ),
          _Onglet(
            texte: 'Inscription',
            actif: inscription,
            onTap: () => onChange(true),
          ),
        ],
      ),
    );
  }
}

class _Onglet extends StatelessWidget {
  const _Onglet({
    required this.texte,
    required this.actif,
    required this.onTap,
  });

  final String texte;
  final bool actif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: actif ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(30),
            boxShadow: actif
                ? [
                    BoxShadow(
                      color: CouleursNutriSnap.texte.withValues(alpha: 0.08),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
          child: Text(
            texte,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: actif
                  ? CouleursNutriSnap.vertSombre
                  : CouleursNutriSnap.texteSecondaire,
            ),
          ),
        ),
      ),
    );
  }
}

class _Bandeau extends StatelessWidget {
  const _Bandeau({
    required this.icone,
    required this.texte,
    required this.couleur,
  });

  final IconData icone;
  final String texte;
  final Color couleur;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: couleur,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(texte, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}
