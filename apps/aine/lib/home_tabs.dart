import 'package:flutter/material.dart';
import 'package:vca_dsm/vca_dsm.dart';

/// Phrase de l'onglet Messages tant qu'aucun message du cercle n'arrive dans l'app.
const noCircleMessagesMessage = 'Pas encore de message de vos proches.';

/// Les quatre onglets de l'accueil, dans l'ordre de la barre du bas des maquettes Aîné
/// (choix d'Antoine, 6 décembre).
enum HomeTab {
  day('Journée', Icons.light_mode_outlined, Icons.light_mode),
  activities('Activités', Icons.local_activity_outlined, Icons.local_activity),
  messages('Messages', Icons.chat_outlined, Icons.chat),
  call('Appeler', Icons.call_outlined, Icons.call);

  const HomeTab(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// La barre du bas de l'app Aîné : un mot sous chaque icône, une entrée de 96 px de haut.
class HomeTabBar extends StatelessWidget {
  const HomeTabBar({super.key, required this.selected, required this.onSelected});

  final HomeTab selected;
  final ValueChanged<HomeTab> onSelected;

  /// Les libellés passent à 20 px gras au lieu de 26 : à 26 px, « Activités » ne tient pas
  /// dans un quart de 390 px (maquettes, docs/marque/ecrans/README.md).
  static const labelSize = 20.0;

  /// La barre garde sa hauteur : au-delà, un texte agrandi déborderait de l'entrée.
  static const maxTextScale = 1.3;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nav = theme.navigationBarTheme;
    return Theme(
      data: theme.copyWith(
        navigationBarTheme: nav.copyWith(
          labelTextStyle: WidgetStatePropertyAll(
            TextStyle(
              fontSize: labelSize,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
      ),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: maxTextScale,
        child: SimoneBarre(
          selectedIndex: selected.index,
          onDestinationSelected: (i) => onSelected(HomeTab.values[i]),
          destinations: [
            for (final tab in HomeTab.values)
              SimoneDestination(icon: tab.icon, selectedIcon: tab.selectedIcon, label: tab.label),
          ],
        ),
      ),
    );
  }
}

/// Le contenu d'un onglet : une colonne qui défile si elle ne tient pas, avec une barre de
/// défilement toujours visible. Un contenu qui défile sans rien le montrer cache un bouton.
class HomeTabView extends StatefulWidget {
  const HomeTabView({super.key, required this.children});

  final List<Widget> children;

  @override
  State<HomeTabView> createState() => _HomeTabViewState();
}

class _HomeTabViewState extends State<HomeTabView> {
  /// Partagé par la zone qui défile et sa barre : sans lui, la barre ne trouve pas son défilement.
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // En haut, comme les maquettes : un contenu court ne flotte pas au milieu de l'écran.
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Scrollbar(
          controller: _scroll,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: widget.children,
            ),
          ),
        ),
      ),
    );
  }
}

/// L'onglet Messages tant que les messages du cercle ne sont pas branchés : une phrase calme,
/// sans bouton qui ne mènerait nulle part.
class NoCircleMessages extends StatelessWidget {
  const NoCircleMessages({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Mes messages',
            style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 24),
        Icon(Icons.chat_outlined, size: 64, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(height: 16),
        Text(
          noCircleMessagesMessage,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
      ],
    );
  }
}
