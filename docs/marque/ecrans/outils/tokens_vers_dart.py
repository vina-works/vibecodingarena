#!/usr/bin/env python3
"""Génère flutter/simone_couleurs.dart depuis styles/tokens.css (une seule source)."""
import re
from pathlib import Path
R = Path(__file__).resolve().parent.parent
css = (R / "styles/tokens.css").read_text(encoding="utf-8")

def bloc(sel):
    m = re.search(re.escape(sel) + r"\s*\{(.*?)\n\}", css, re.S)
    return dict(re.findall(r"--c-([\w-]+):\s*(#[0-9A-Fa-f]{6})", m.group(1)))

clair = bloc('[data-theme="clair"]')
themes = {"clair": clair, "sombre": {**clair, **bloc('[data-theme="sombre"]')}, "contraste": {**clair, **bloc('[data-theme="contraste"]')}}
C = lambda h: "Color(0xFF" + h[1:].upper() + ")"

ROLES = [("primary", "foret-profond"), ("onPrimary", "sur-foret"), ("primaryContainer", "sauge-fond"), ("onPrimaryContainer", "foret-profond"),
         ("secondary", "foret"), ("onSecondary", "sur-foret"), ("secondaryContainer", "foret-profond"), ("onSecondaryContainer", "sur-foret"),
         ("tertiary", "action"), ("onTertiary", "sur-action"), ("tertiaryContainer", "statut-attente-fond"), ("onTertiaryContainer", "statut-attente"),
         ("error", "statut-personne"), ("onError", "sur-action"), ("errorContainer", "statut-personne-fond"), ("onErrorContainer", "statut-personne"),
         ("surface", "papier"), ("onSurface", "encre"), ("onSurfaceVariant", "encre-douce"),
         ("surfaceContainerLowest", "carte"), ("surfaceContainerLow", "carte"), ("surfaceContainer", "papier"),
         ("surfaceContainerHigh", "sauge-fond"), ("surfaceContainerHighest", "sauge-fond"),
         ("outline", "trait-fort"), ("outlineVariant", "trait"), ("inverseSurface", "encre"), ("onInverseSurface", "papier"),
         ("inversePrimary", "sauge"), ("surfaceTint", "foret")]
EXT = ["statut-personne", "statut-personne-fond", "statut-attente", "statut-attente-fond", "statut-ok", "statut-ok-fond",
       "terracotta", "sauge", "focus", "aidant-1", "aidant-2", "aidant-3", "aidant-4", "aidant-5", "aidant-6", "aidant-7", "aidant-eteint"]
camel = lambda s: re.sub(r"-(\w)", lambda m: m.group(1).upper(), s)

out = ["// Généré par outils/tokens_vers_dart.py depuis styles/tokens.css. Ne pas modifier à la main.",
       "// Simone : ColorScheme Material 3 (3 thèmes) et ThemeExtension pour les couleurs sans rôle M3.",
       "// À vérifier par l'équipe Flutter : non compilé dans le conteneur qui l'a produit.",
       "// Ce fichier vit dans docs/, hors de tout package : flutter analyze le lit quand même.",
       "// ignore_for_file: depend_on_referenced_packages",
       "import 'package:flutter/material.dart';", ""]
for nom, t in themes.items():
    br = "Brightness.dark" if nom == "sombre" else "Brightness.light"
    out.append(f"const ColorScheme simone{nom.capitalize()} = ColorScheme(")
    out.append(f"  brightness: {br},")
    out += [f"  {r}: {C(t[k])}, // {k}" for r, k in ROLES]
    out += ["  shadow: Color(0xFF000000),", "  scrim: Color(0xFF000000),", ");", ""]
out.append("@immutable")
out.append("class SimoneCouleurs extends ThemeExtension<SimoneCouleurs> {")
out.append("  const SimoneCouleurs({" + ", ".join(f"required this.{camel(k)}" for k in EXT) + "});")
out += [f"  final Color {camel(k)};" for k in EXT]
out.append("")
out.append("  /// Couleur d'un aidant, attribuée dans l'ordre d'arrivée dans le cercle (1 à 7).")
out.append("  Color aidant(int rang) => [" + ", ".join(camel(f"aidant-{i}") for i in range(1, 8)) + "][(rang - 1) % 7];")
for nom, t in themes.items():
    out.append(f"  static const {nom} = SimoneCouleurs(" + ", ".join(f"{camel(k)}: {C(t[k])}" for k in EXT) + ");")
out.append("")
out.append("  @override")
out.append("  SimoneCouleurs copyWith() => this;")
out.append("  @override")
out.append("  SimoneCouleurs lerp(ThemeExtension<SimoneCouleurs>? other, double t) => other is SimoneCouleurs && t >= 0.5 ? other : this;")
out.append("}")
(R / "flutter/simone_couleurs.dart").write_text("\n".join(out) + "\n", encoding="utf-8")
print("ok")
