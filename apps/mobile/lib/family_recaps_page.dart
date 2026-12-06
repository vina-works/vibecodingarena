import 'package:flutter/material.dart';
import 'package:vca_recap/vca_recap.dart';

/// Écran plein affichant les Carnets du mois d'un proche dans l'app Famille.
class FamilyRecapsPage extends StatefulWidget {
  const FamilyRecapsPage({
    super.key,
    required this.careRecipientId,
    required this.useCases,
    this.onOpenUrl,
    this.now,
  });

  final String careRecipientId;
  final RecapUseCases useCases;
  final RecapUrlOpener? onOpenUrl;

  /// Injecté par les tests pour fixer le mois sélectionné.
  final DateTime Function()? now;

  @override
  State<FamilyRecapsPage> createState() => _FamilyRecapsPageState();
}

class _FamilyRecapsPageState extends State<FamilyRecapsPage> {
  late final RecapController _controller;

  @override
  void initState() {
    super.initState();
    _controller = _SafeRecapController(widget.useCases, now: widget.now);
    _controller.loadRecaps(widget.careRecipientId);
  }

  @override
  void didUpdateWidget(covariant FamilyRecapsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.careRecipientId != widget.careRecipientId) {
      _controller.loadRecaps(widget.careRecipientId);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isNarrow = MediaQuery.sizeOf(context).width <= 360;

    // À 320 px de large, la Row de MonthlyRecapsSection déborde de 21 px avec
    // les réglages par défaut car la carte du package ne descend pas sous
    // ~300 px (le package est hors périmètre de ce ticket).
    // Réduire la marge de page à 12 px et compacter les boutons
    // (padding horizontal de 12 px et VisualDensity.compact) supprime le
    // débordement sans altérer la taille de police.
    final scaffold = Scaffold(
      appBar: AppBar(title: const Text('Carnets du mois')),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(isNarrow ? 12 : 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Retrouve les souvenirs de ton proche, mois par mois.'),
                const SizedBox(height: 16),
                MonthlyRecapsSection(
                  controller: _controller,
                  careRecipientId: widget.careRecipientId,
                  allowGenerate: true,
                  onOpenUrl: widget.onOpenUrl,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (!isNarrow) return scaffold;

    return Theme(
      data: Theme.of(context).copyWith(
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            visualDensity: VisualDensity.compact,
          ),
        ),
      ),
      child: scaffold,
    );
  }
}

/// Contrôleur sécurisé ignorant les notifications émises après sa libération.
///
/// Si l'écran est fermé pendant un chargement asynchrone, la réponse du use case
/// arrive après `dispose()`. Comme le package `vca_recap` est hors périmètre de ce
/// ticket et notifie systématiquement ses écouteurs en fin de requête, neutraliser
/// `notifyListeners()` une fois libéré évite une exception ChangeNotifier.
class _SafeRecapController extends RecapController {
  _SafeRecapController(super.useCases, {super.now});

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
