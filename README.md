# AtelierRAW v4.0 — Studio photo pro iOS & iPadOS (SwiftUI · Auto Parfait · IA Portrait · Pellicules · Dehaze · RAW · Ultra-HD)

**AtelierRAW** est une application iOS & iPadOS native en **SwiftUI + CoreImage (Metal RGBA16F) + Vision + PencilKit**, inspirée de l'ergonomie sombre de Lightroom / Photoshop, avec un workflow **GitHub Actions macOS** prêt à générer automatiquement **`AtelierRAW.ipa`** (non signé, installable via AltStore, Sideloadly, SideStore ou TrollStore).

## Nouveautés v4.0

- **Mode « Auto Parfait » (`SmartAutoEngine`)** : analyse réelle de l'histogramme (`p2`/`p10`/`p50`/`p90`/`p98`), gamme dynamique, balance des blancs **grey-world**, saturation et visages Vision → ajuste exposition, HL/Ombres, blancs/noirs, Dehaze, WB, vibrance et portrait avec **rapport clair des corrections**
- **IA Portrait & Confidentialité (`PortraitAIEngine`)** :
  - Détection de visages **Apple Vision** (`VNDetectFaceRectanglesRequest`)
  - **Lissage peau doux**, **Éclairage visage**, **Correction yeux rouges**
  - **Floutage / Pixellisation auto des visages** (confidentialité avant partage)
  - **Auto-recadrage intelligent** centré sur les visages (`1:1`, `4:5`, `9:16`, `16:9`)
- **Dehaze pro, Vignettage déplaçable & 6 Pellicules cultes** :
  - **Dehaze** (correction du voile atmosphérique + mode brume négatif)
  - **Vignettage déplaçable** (`CIVignetteEffect` : rayon, douceur, centre X/Y sur le sujet)
  - **6 simulateurs argentiques** : *Portra 400*, *CineStill 800T*, *Velvia 50*, *Ektachrome*, *Ilford HP5*, *Tri-X 400*
- **Snapshots, Palette de 5 couleurs & Confidentialité EXIF** :
  - **Variantes nommées (Snapshots)** pour comparer/basculer entre plusieurs looks
  - **Palette de 5 couleurs dominantes** (tap pour copier `#HEX` + **bandeau palette** sur le canevas et à l'export)
  - **Nettoyeur GPS & infos boîtier + Éditeur Auteur / Copyright / Légende** à l'export
- **Comparaison Côte-à-Côte & 60 fps adaptatif** :
  - Bouton comparateur cyclique : *Désactivé* → *Curseur scindé* → *Côte-à-Côte*
  - **Color Cube 3D adaptatif** : **`17³`** pendant le glissement des curseurs (**60 fps fluide**) et **`32³`** au relâchement / export

## Nouveautés v3.0

- **Mode Auto Ultra-HD & Traitement Optimal (`OptimalUHDEngine`)** : bouton rapide **`UHD`** en haut + carte dédiée dans *IA & 4×* (balance dynamique, débruitage adaptatif, clarté multi-échelles, netteté luminance anti-halo et Upscale 2× sans perte automatique jusqu'à `8192 px`)
- **Masques Dégradé Linéaire & Radial** (façon Lightroom) : poignées interactives directement sur la photo, douceur (*Feather*), inversion et **aperçu masque rouge rubis**
- **Optique, Perspective & Tilt-Shift** :
  - **Redressement auto d'horizon** par **Apple Vision** (`VNDetectHorizonRequest`)
  - **Perspective verticale / horizontale (Keystone)** + **Distorsion optique**
  - **Tilt-Shift** (flou maquette / bokeh directionnel via `CIMaskedVariableBlur`)
- **Studio Créatif & Double Exposition** :
  - **Halation cinéma (CineStill 800T)** autour des hautes lumières
  - **Contour studio (sticker)** + **Ombre portée** autour du sujet détouré IA
  - **Double exposition** (importer une 2e photo en calque avec opacité & modes de fusion)
- **Productivité & Confort** :
  - **Export par lot (Batch Export)** jusqu'à 20 photos avec look/LUT/cadre/Auto-UHD
  - **Copier / Coller les réglages** entre photos
  - **Prévisualisation live du cadre & filigrane** directement sur le canevas
  - **Mode Plein Écran (Focus)** + **Auto-sauvegarde**
  - **Raccourcis clavier iPad** (`⌘Z`, `⌘⇧Z`, `⌘S`, `⌘E`, `⌘F`, `⌘U`, `Espace` Avant/Après)

## Nouveautés v2.0

- **Pro Color (`Couleur+`)** :
  - **Courbes RVB interactives** (5 points lissés Catmull-Rom sur canaux Master / Rouge / Vert / Bleu + histogramme de fond)
  - **Mixeur HSL 8 couleurs** (Rouge, Orange, Jaune, Vert, Cyan, Bleu, Violet, Magenta — Teinte, Saturation, Luminance)
  - **Color Grading 3 voies** (roues Ombres / Tons moyens / Hautes lumières + balance)
  - **Import de LUTs 3D `.cube`** (Adobe / DaVinci Resolve via `CIColorCubeWithColorSpace`)
  - Le tout fusionné dans un **seul 3D Color Cube `32³` GPU** ultra-rapide !
- **Retouches locales IA & Tampon de duplication** :
  - Réglages indépendants **Sujet IA** vs **Fond IA** grâce au masque Vision
  - **Tampon de duplication (Clone Stamp)** avec pinceau adouci et viseur source
  - **Loupe de précision ×2,6** flottant au-dessus du doigt pendant la retouche
- **Workflow pro** :
  - **Mes presets personnalisés** (sauvegarde JSON locale dans *Filtres*)
  - **Projets récents** sauvegardés localement (reprise non destructive depuis l'écran d'accueil)
  - **Alertes Zebra** (hautes lumières cramées en rouge / ombres bouchées en bleu)
- **Cadres galerie, Filigrane EXIF & Calques avancés** :
  - Cadres *Galerie blanc*, *Studio noir*, *Polaroid EXIF* (focale, ouverture, vitesse, ISO automatiques) + filigrane
  - **Opacité + modes de fusion** (*Normal*, *Produit*, *Écran*, *Incrustation*, *Tamisée*) sur les calques + correction de l'historique Annuler/Rétablir
- **Interface iPad optimisée** : canvas pleine hauteur à gauche + panneau latéral inspecteur fixe (`356 pt`) à droite.

## Fonctionnalités de base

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
  - **Textes** stylisables (4 typographies, 8 couleurs, ombre, opacité, modes de fusion, glisser/pincer/pivoter, double-tap pour éditer)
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
