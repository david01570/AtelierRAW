# AtelierRAW — Éditeur photo pro iOS (SwiftUI · RAW · TIFF · IA · Upscale 4×)

**AtelierRAW** est une application iOS native en **SwiftUI + CoreImage (Metal RGBA16F) + Vision + PencilKit**, inspirée de l'ergonomie sombre de Lightroom / Photoshop, avec un workflow **GitHub Actions macOS** prêt à générer automatiquement le fichier **`AtelierRAW.ipa`** (non signé, installable via AltStore, Sideloadly, SideStore ou TrollStore).

## Fonctionnalités incluses

- **Support RAW & formats pro** (`RawLoader.swift`)
  - Décodage natif **`CIRAWFilter`** : DNG, CR2, CR3, NEF, ARW, RAF, ORF, RW2…
  - Ouverture de **TIFF 8/16 bits**, HEIC, PNG, JPEG, WebP (via Photothèque ou app **Fichiers**)
  - Onglet **RAW** dédié : boost dynamique, récupération des ombres, tone map local, réduction bruit luminance/chroma, détails capteur, correction optique
  - Inspecteur **EXIF / Métadonnées** (boîtier, objectif, focale, ouverture, vitesse, ISO, espace couleur, profondeur en bits)
- **Réglages complets & non destructifs** (pipeline Metal linéaire 16 bits flottant)
  - **Lumière** : Exposition (EV), Contraste, Hautes lumières, Ombres, Blancs, Noirs, Luminosité, Gamma
  - **Couleur** : Température, Teinte, Vibrance, Saturation, Décalage de teinte, Noir & Blanc pur
  - **Détail** : Netteté luminance, Clarté (micro-contraste), Réduction du bruit
  - **Effets** : Vignettage, Voile mat (Fade), Grain argentique, Halo doux (Bloom)
  - **12 Filtres / Presets** avec vignettes en direct et curseur d'intensité
- **Recadrage & Géométrie**
  - Cadre interactif à règle des tiers avec poignées d'angle (sans double-recadrage en aperçu)
  - Ratios : Libre, Orig., 1:1, 4:5, 3:2, 4:3, 16:9, 9:16
  - Redressement d'horizon (-45° à +45° avec zoom automatique anti-bords noirs), rotation ±90°, miroir H/V
- **Outils IA 100 % locaux (hors-ligne)**
  - **Amélioration Auto IA** : analyse CoreImage mappée sur des curseurs modifiables
  - **Suppression / remplacement de fond IA** : Apple **Vision** (`VNGenerateForegroundInstanceMaskRequest` iOS 17+, repli segmentation personne) — fond transparent, blanc, noir, studio, couleur, ou **Flou Portrait IA**
  - **Gomme magique** : pinceau interactif + inpainting multi-échelles par diffusion depuis les textures voisines
- **Upscaling sans perte (1× / 2× / 4×)**
  - Redimensionnement progressif par paliers de 2× (`CILanczosScaleTransform` en RGBA16F) avec débruitage fin préalable et récupération de netteté luminance anti-halo (plafond de sécurité GPU à `8192 px`)
- **Calques : Dessin, Texte, Formes & Stickers**
  - **PencilKit** (`PKCanvasView` + palette Apple `PKToolPicker`, doigt et Apple Pencil)
  - **Textes** stylisables (4 typographies, 8 couleurs, ombre, glisser/pincer/pivoter, double-tap pour éditer)
  - **Formes & stickers** (SF Symbols, rectangles, cercles, flèches, étoiles, badges plein/contour)
- **Workflow pro**
  - Histogramme **RGB + Luminance** temps réel (`CIAreaHistogram`)
  - **Avant / Après** : curseur de comparaison scindée **et** bouton œil (appui maintenu)
  - Historique **Annuler / Rétablir** jusqu'à 40 états
  - Zoom par pincement (jusqu'à 6×) et double-tap
- **Export haute qualité**
  - **JPEG** / **HEIC** (qualité réglable)
  - **PNG** (8 ou **16 bits sans perte**, transparence)
  - **TIFF** (**16 bits sans perte**, LZW ou non compressé)
  - **WebP** réel avec ou sans perte via **`SDWebImage/libwebp-Xcode` 1.6.0**
  - Profils **Display P3** ou **sRGB**, conservation EXIF, sauvegarde Photos ou Partage / Fichiers

---

## Générer le fichier `.ipa` (sans Mac)

Comme Xcode ne tourne que sur macOS, le dépôt inclut un workflow GitHub Actions prêt à l'emploi : [build-ipa.yml](.github/workflows/build-ipa.yml).

1. **Crée un dépôt GitHub** (public ou privé) et pousse ce dossier `AtelierRAW/` :
   ```bash
   cd AtelierRAW
   git init -b main
   git add .
   git commit -m "Initial commit: AtelierRAW iOS app"
   git remote add origin https://github.com/<TON_PSEUDO>/AtelierRAW.git
   git push -u origin main
   ```
2. Va dans l'onglet **Actions** de ton dépôt GitHub.
3. Le workflow **Build AtelierRAW IPA** se lance automatiquement sur un runner `macos-15` :
   - installe **XcodeGen** ;
   - génère `AtelierRAW.xcodeproj` depuis `project.yml` ;
   - résout `libwebp-Xcode` via SwiftPM ;
   - compile l'archive iOS non signée ;
   - empaquète **`AtelierRAW.ipa`**.
4. Télécharge l'artefact **`AtelierRAW-unsigned-ipa`** (valable 30 jours) en bas de la page du run.
5. *(Optionnel)* Pousse un tag `v1.0.0` (`git tag v1.0.0 && git push origin v1.0.0`) pour créer automatiquement une **GitHub Release** avec le `.ipa` attaché.

### Installer `AtelierRAW.ipa` sur iPhone
- **AltStore / SideStore** : ouvre le `.ipa` depuis Fichiers dans AltStore/SideStore (compte Apple gratuit, signature renouvelée tous les 7 jours).
- **Sideloadly** : glisse `AtelierRAW.ipa` dans Sideloadly (PC Windows ou Mac).
- **TrollStore** (si appareil compatible) : installation permanente sans re-signature.

---

## Vérification locale (Linux / sans Xcode)

```bash
python3 scripts/validate_project.py
```

Vérifie la validité de `project.yml`, `build-ipa.yml`, `Info.plist`, des JSON d'`Assets.xcassets`, de l'icône `1024×1024 RGB`, l'équilibre des délimiteurs Swift, l'absence de types dupliqués, l'unicité de `@main` et certains pièges SwiftUI courants.

---

## Structure du projet

```text
AtelierRAW/
├── project.yml
├── .github/workflows/build-ipa.yml
├── scripts/validate_project.py
└── AtelierRAW/
    ├── App/           # AtelierRAWApp.swift, Info.plist
    ├── Models/        # EditState, FilterPreset, OverlayItem, ExportSettings, EditorTool, ImageDocument
    ├── Engine/        # ImageProcessor, RawLoader, AIEngine, UpscalerEngine, HistogramEngine, ExportEngine
    ├── ViewModels/    # PhotoEditorViewModel
    ├── Views/         # ContentView, WelcomeEmptyView, Components/, Panels/, Canvas/
    ├── Utilities/     # Theme, DocumentPicker, SampleImageGenerator
    └── Resources/     # Assets.xcassets (AppIcon 1024×1024, AccentColor)
```
