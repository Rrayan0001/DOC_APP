<div align="center">

<img src="assets/readme/hero-banner.svg" alt="DOC_APP — Riptide Offline ID & Card Vault" width="100%" />

<br />

<h3>Your offline-first, AES-256 encrypted pocket vault for government IDs, credit/debit cards, and official portals.</h3>

<p>
  On-device OCR &bull; Smart Card &amp; CVV Intelligence &bull; Daily Auto-Fix Analyzer &bull; Local AI Semantic Search &bull; Irreversible Pixel Redaction
</p>

<!-- Download CTA -->
<p>
  <a href="https://github.com/Rrayan0001/DOC_APP/raw/main/app-arm64-v8a-release.apk">
    <img src="https://img.shields.io/badge/DOWNLOAD_DOC__APP_APK-arm64--v8a_(direct)-3EA3E1?style=for-the-badge&logo=android&logoColor=080D14&labelColor=080D14" alt="Download DOC_APP Android APK" />
  </a>
  <a href="app-arm64-v8a-release.apk">
    <img src="https://img.shields.io/badge/VIEW_APK_FILE-DOC__APP-2475C4?style=for-the-badge&logo=github&logoColor=D8F5F3&labelColor=080D14" alt="View APK in repo" />
  </a>
</p>

<!-- Stack & Status Badges -->
<p>
  <img src="https://img.shields.io/badge/Flutter-3.47%2B-3EA3E1?style=flat-square&logo=flutter&logoColor=D8F5F3&labelColor=0D1622" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-3.13%2B-2475C4?style=flat-square&logo=dart&logoColor=D8F5F3&labelColor=0D1622" alt="Dart" />
  <img src="https://img.shields.io/badge/Storage-AES--256_Hive-5CE1B8?style=flat-square&logo=letsencrypt&logoColor=080D14&labelColor=0D1622" alt="AES-256 Hive" />
  <img src="https://img.shields.io/badge/OCR-ML_Kit_On--Device-1A5CAC?style=flat-square&logo=google&logoColor=D8F5F3&labelColor=0D1622" alt="ML Kit OCR" />
  <img src="https://img.shields.io/badge/Local_AI-MiniLM--L6--v2-3EA3E1?style=flat-square&labelColor=0D1622" alt="MiniLM Local AI" />
  <img src="https://img.shields.io/badge/Tests-55%2F55_Passing-5CE1B8?style=flat-square&labelColor=0D1622" alt="55/55 Tests Passing" />
</p>

<p>
  <a href="#-download">Download</a> &bull;
  <a href="#-features">Features</a> &bull;
  <a href="#-how-it-works">How It Works</a> &bull;
  <a href="#-smart-card--document-engine">Smart Engine</a> &bull;
  <a href="#-security--privacy">Security</a> &bull;
  <a href="#-riptide-pixel-theme">Theme</a> &bull;
  <a href="#-build-from-source">Build</a>
</p>

</div>

<p align="center">
  <img src="assets/readme/divider.svg" alt="" width="100%" />
</p>

## 📲 Download

<img src="assets/readme/paka-icon.png" alt="DOC_APP App Icon" width="84" align="right" />

Download **DOC_APP** directly from this repository — no Play Store account, no tracking, no cloud sign-up:

- **Direct Download (Recommended for modern Android phones):** [**`app-arm64-v8a-release.apk`**](https://github.com/Rrayan0001/DOC_APP/raw/main/app-arm64-v8a-release.apk)
- **Browse in Repo:** [`app-arm64-v8a-release.apk`](app-arm64-v8a-release.apk)

> **Repo URL:** `https://github.com/Rrayan0001/DOC_APP.git`
>
> *No cloud backend required — once installed, DOC_APP works 100% offline. Optional one-time ~23 MB AI model download enables semantic search.*

<p align="center">
  <img src="assets/readme/divider.svg" alt="" width="100%" />
</p>

## ⚡ Features

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>🔐 AES-256 Encrypted Vault</h3>
      All document records, extracted fields, portal bookmarks, and app settings live inside <b>AES-256 encrypted Hive boxes</b>. The master key is generated on first launch and sealed in Android Keystore / iOS Keychain.
    </td>
    <td width="50%" valign="top">
      <h3>🧠 Smart Card &amp; CVV Engine</h3>
      Pure-Dart parser built for real-world Indian cards (<b>SBI, HDFC, ICICI, Axis, Kotak, RuPay, Visa, Mastercard, Amex</b>). Handles multi-line numbers, OCR lookalikes (<code>O→0</code>, <code>I→1</code>, <code>S→5</code>), Luhn checks, BIN brand lookup, <code>MM/YY</code> expiry, and unlabeled back-side CVV codes.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>🔄 Daily Internal Analyzer</h3>
      Built-in <code>VaultAnalyzerService</code> automatically audits your vault every <b>24 hours</b> — or tap <b>FIX ALL</b> anytime for <i>Quick Fix</i> (re-parse &amp; repair cards) or <i>Deep Rescan</i> (re-OCR every image).
    </td>
    <td width="50%" valign="top">
      <h3>📷 Quality-Gated On-Device OCR</h3>
      Background-isolate CV checks catch <b>blur, darkness, glare, and low contrast</b> before OCR runs. Supports Latin + <b>Devanagari</b> bilingual fallback (for Aadhaar &amp; Indian IDs) and up to 5-page PDFs via <code>pdfrx</code>.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>✨ Local AI Semantic Search</h3>
      Opt-in quantized <b>MiniLM-L6-v2</b> model runs 100% offline on device. Search by meaning (not just exact keywords), auto-suggest categories, and discover <b>Related Documents</b> via cosine similarity.
    </td>
    <td width="50%" valign="top">
      <h3>🛡️ Irreversible Pixel Redaction</h3>
      Before sharing any ID or card, toggle categories to destroy (<code>NUMBERS</code>, <code>NAME</code>, <code>DOB</code>, <code>ADDRESS</code>). Sensitive bounding boxes are permanently destroyed with <b>18 px block-averaging pixelation</b>.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>📋 Universal Tap-to-Copy</h3>
      Copies <b>card numbers, Aadhaar, and CVV without spaces or dashes</b> and trims newlines on every field so strict payment, banking, and KYC inputs accept pasted values reliably. Includes inline <b>Edit / + Add</b> field controls.
    </td>
    <td width="50%" valign="top">
      <h3>🌐 Government Portal Launcher</h3>
      Pre-seeded quick-launch grid for <b>DigiLocker</b>, <b>Income Tax</b>, <b>UIDAI (Aadhaar)</b>, <b>Parivahan</b>, and <b>EPFO</b> — add or remove any portal in seconds.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>📦 Phone-to-Phone Encrypted Backup</h3>
      Switching phones? Export your entire vault (metadata + fields + portals + PDF/image binaries) into one <b>PBKDF2 + AES-256-GCM</b> <code>.docapp</code> file, transfer via Nearby Share / LocalSend / USB / Drive, and restore on your new Android device with your passphrase.
    </td>
    <td width="50%" valign="top">
      <h3>🔒 Full At-Rest Encryption &amp; FLAG_SECURE</h3>
      Both Hive metadata (AES-256) and stored document files (<b>AES-256-GCM</b> <code>.enc</code>) are encrypted on disk. Android <code>FLAG_SECURE</code> blocks screenshots and hides IDs in the recents switcher. Includes one-tap legacy file upgrade in Settings.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>💳 Virtual Cards, Front+Back &amp; Expiry Alerts</h3>
      Dedicated <b>Front + Back</b> card capture reads number/expiry and back-side CVV together. View sleek Riptide virtual cards with <b>masked CVV &amp; card digits</b> (tap to reveal), pin favorites to the top, organize with custom <code>#tags</code>, and see alerts for expired or soon-expiring IDs/cards (≤60 days).
    </td>
    <td width="50%" valign="top">
      <h3>⚙️ Unified Settings &amp; PIN Control</h3>
      Manage Backup/Restore, Change PIN (plus first-time PIN confirmation), file encryption audit, daily auto-analyzer toggle, sensitive field masking, Dark/Light/System theme, and temp cache cleanup from one crisp screen.
    </td>
  </tr>
</table>

<p align="center">
  <img src="assets/readme/divider.svg" alt="" width="100%" />
</p>

## 🔄 How It Works

```mermaid
flowchart LR
    A["🔒 LockScreen\nSalted SHA-256 PIN\n+ Biometrics"] --> B["🏠 HomeScreen\nDaily Auto-Analyzer\n+ AI Warmup"]
    B --> C["📂 Upload / Scan\nFilePicker or ML Kit\nDocument Scanner"]
    C --> D["🧪 Quality Gate\nBlur • Luma • Glare\nContrast (Isolate)"]
    D --> E["🔤 ML Kit OCR\nLatin + Devanagari\nImages & PDFs"]
    E --> F["🧠 DocumentParser\nLuhn • Verhoeff • BIN\nCVV • Stoplist"]
    F --> G[("🔐 Hive AES-256\nEncrypted Vault\n+ MiniLM Vectors")]
    G --> H["👁️ In-App Viewer\npdfrx + Zoom"]
    G --> I["🛡️ Pixel Redactor\n18px Destroy + Share"]
```

<p align="center">
  <img src="assets/readme/divider.svg" alt="" width="100%" />
</p>

## 🧠 Smart Card & Document Engine

| Document Type | Extracted Fields | Validation & Intelligence |
| :--- | :--- | :--- |
| **Credit / Debit Cards** | `cardNumber`, `cardBrand`, `cvv`, `expiry`, `name`, `documentType` | Luhn check + multi-line / OCR-digit recovery (`O/I/S/B/G/Z`) + BIN brand inference + card-back CVV detection (`CVV`, `CW`, `CSC`, signature strip) + blocks Aadhaar leakage |
| **Aadhaar Card** | `aadhaar`, `name`, `dob`, `address` | Verhoeff checksum verification + explicit Aadhaar context guard (never triggers on cards or random invoices) |
| **PAN Card** | `pan`, `name`, `dob` | Regex `^[A-Z]{5}\d{4}[A-Z]$` + bilingual OCR support |
| **Passport** | `passport`, `name`, `dob`, `issueDate`, `expiry` | Passport format detection + multi-date label extraction |
| **Driving Licence** | `name`, `dob`, `issueDate`, `expiry`, `address` | Auto-routed to `Vehicle` category |
| **Voter ID / Tax / Edu** | `name`, `dob`, `address`, `documentType` | Keyword + optional MiniLM semantic category suggestion (`Tax`, `Education`, `ID`, `Cards`, `Vehicle`, `Other`) |

### Manual & Scheduled Auto-Fix (`VaultAnalyzerService`)
- **Daily Schedule:** automatically checks on open/resume if `>= 24h` elapsed since the last pass (toggle via `DAILY` / `OFF`).
- **Quick Fix All:** instantly re-parses every document's OCR text with the latest parser rules and re-OCRs only suspect/missing cards.
- **Deep Rescan:** re-runs full ML Kit OCR on every image/PDF file and refreshes local semantic embeddings.
- **Manual Override:** tap the edit icon on any field inside `DocumentDetailScreen` to fix or remove a value, or tap **`+ ADD`** to insert a missing `CVV` or `Name`.

<p align="center">
  <img src="assets/readme/divider.svg" alt="" width="100%" />
</p>

## 🎨 Riptide Pixel Theme

DOC_APP ships with a custom **retro pixel-art UI** (ordered 4×4 Bayer dithered wave banners, discrete 11×11 pixel shield emblem, equalizer category bar strip, sharp 2–4 px pixel frames) built strictly around the **Riptide** color palette:

<p align="center">
  <img src="assets/readme/riptide-palette.svg" alt="Riptide Color Palette: #D8F5F3 #3EA3E1 #2475C4 #1A5CAC #080D14" width="100%" />
</p>

| Token | Hex | Usage |
| :--- | :---: | :--- |
| **Ice** | `#D8F5F3` | Hero numerals, primary dark-mode ink, luminous highlight bars |
| **Sky** | `#3EA3E1` | Primary interactive accent, active chips, FAB, copy badges |
| **Ocean** | `#2475C4` | Secondary accents, selected states, progress & chart fills |
| **Royal** | `#1A5CAC` | Deep structural tones, dither gradient midpoints, light muted text |
| **Abyss** | `#080D14` | Midnight dark-mode canvas, high-contrast ink on bright buttons |

> Defaults to **Dark Mode** for the signature midnight pixel look, with a one-tap toggle to an icy **Light Mode** derived from the same palette.

<p align="center">
  <img src="assets/readme/divider.svg" alt="" width="100%" />
</p>

## 🔐 Security & Privacy

| Layer | Implementation |
| :--- | :--- |
| **Metadata Encryption** | AES-256 via `HiveAesCipher` (`documents`, `sites`, `settings` boxes) |
| **Key Management** | CSPRNG key stored in Android Keystore / iOS Keychain (`flutter_secure_storage`) |
| **PIN Security** | Salted SHA-256 hash (`pin_salt` + `pin_hash`); legacy plaintext PINs auto-upgrade on login |
| **Brute-Force Protection** | Exponential backoff lockout after 3 failed attempts (`15s → 30s → 60s → 120s → 300s`), persisted across restarts |
| **Biometric Unlock** | `local_auth` fingerprint / Face ID / device credential support |
| **Auto-Lock & Anti-Bypass** | Lifecycle observer re-locks on app background/resume; `PopScope(canPop: false)` prevents back-button bypass; smart suspension during native picker/scanner/share sheets |
| **Data Residency** | Zero telemetry, zero analytics, zero cloud APIs. Only network calls are the opt-in ~23 MB MiniLM download and portal favicons |

<details>
<summary><b>Recently Shipped Hardening</b></summary>

- [x] Encrypt copied document binaries (images/PDFs) at rest with AES-256-GCM + Settings legacy file upgrade
- [x] Add Android `FLAG_SECURE` to block screenshots & app-switcher thumbnails
- [x] Add iOS `NSFaceIDUsageDescription`, `NSCameraUsageDescription`, and `NSPhotoLibraryUsageDescription` in `Info.plist`
- [x] Per-page OCR bounding boxes in multi-page PDF redaction + automatic cleanup of temp redacted PNGs
- [x] First-time PIN confirmation + Change PIN flow + Encrypted `.docapp` phone-to-phone backup & restore

</details>

<p align="center">
  <img src="assets/readme/divider.svg" alt="" width="100%" />
</p>

## 🧱 Tech Stack

| Category | Package | Version |
| :--- | :--- | :---: |
| **Encrypted DB** | `hive` / `hive_flutter` | `^2.2.3` / `^1.1.0` |
| **Secure Storage** | `flutter_secure_storage` | `^11.2.0` |
| **Authentication** | `local_auth` + `crypto` | `^3.0.2` / `^3.0.6` |
| **OCR & Scanner** | `google_mlkit_text_recognition` + `google_mlkit_document_scanner` | `^1.0.2` / `^0.7.2` |
| **PDF & Imaging** | `pdfrx` + `image` | `^2.12.0` / `^4.13.1` |
| **Local AI** | `ai_core_codespark` (`MiniLM-L6-v2`) | `^0.2.0` |
| **Files & Share** | `file_picker` + `path_provider` + `share_plus` + `url_launcher` | latest |
| **UI & Motion** | `flutter_animate` + `flutter_svg` + `cached_network_image` | latest |

<p align="center">
  <img src="assets/readme/divider.svg" alt="" width="100%" />
</p>

## 📁 Project Structure

```text
lib/
├── main.dart                         # App entry, lifecycle auto-lock, daily analyzer trigger
├── theme/
│   └── app_theme.dart                # Riptide color tokens, light/dark pixel ThemeData
├── widgets/
│   ├── pixel_ui.dart                 # PixelDitherBanner, PixelBarStrip, PixelVaultMark
│   └── vault_logo.dart               # Vector shield logo helper
├── services/
│   ├── vault_store.dart              # AES-256 Hive init, Keychain key, legacy migration
│   ├── document_parser.dart          # Pure-Dart card/CVV/ID/date/name extractor (Luhn + Verhoeff)
│   ├── vault_analyzer_service.dart   # Daily + on-demand vault auditor & card fixer
│   ├── ocr_service.dart              # ML Kit (Latin + Devanagari) & pdfrx PDF rendering
│   ├── image_quality_service.dart    # Isolate CV gate: blur, brightness, glare, contrast
│   ├── embedding_service.dart        # On-device MiniLM-L6-v2 search & related docs
│   └── redaction_service.dart        # Bounding-box detection + irreversible 18px pixelation
└── screens/
    ├── lock_screen.dart              # Riptide pixel PIN keypad + biometric unlock
    ├── home_screen.dart              # Navigation shell + DashboardHeader + analyzer bar
    ├── documents_screen.dart         # Grid, hybrid AI search, category chips, upload/scan
    ├── document_detail_screen.dart   # Fields, edit/+add, universal tap-to-copy, related docs
    ├── file_viewer_screen.dart       # In-app PDF & pinch-to-zoom image viewer
    ├── redact_preview_screen.dart    # Interactive redaction toggle & share sheet
    └── websites_screen.dart          # Government portal bookmarks launcher
```

<p align="center">
  <img src="assets/readme/divider.svg" alt="" width="100%" />
</p>

## 🛠️ Build From Source

### Prerequisites
- Flutter SDK `3.47+` (Dart `3.13+`)
- Android SDK (`compileSdk 36`) for Android builds
- For iOS ML Kit OCR, run `bash ios/download_mlkit_bundles.sh` and add `LatinOCRResources.bundle` to Xcode's *Copy Bundle Resources*

### Run & Test

```bash
# Clone the repo
git clone https://github.com/Rrayan0001/DOC_APP.git
cd DOC_APP

# Install dependencies
flutter pub get

# Run unit tests (46 tests covering parser, cards/CVV, embeddings, image quality & redaction)
flutter test

# Static analysis
flutter analyze

# Run on a connected device
flutter run
```

### Build Release APKs

```bash
# Split per ABI (recommended — smallest download per device)
flutter build apk --release --split-per-abi

# Output location:
# build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
# build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk
# build/app/outputs/flutter-apk/app-x86_64-release.apk
```

<p align="center">
  <img src="assets/readme/divider.svg" alt="" width="100%" />
</p>

<div align="center">

### Built with Flutter, on-device AI & the Riptide pixel palette.

**DOC_APP** — *Your IDs belong on your phone, not someone else's cloud.*

<br />

<a href="https://github.com/Rrayan0001/DOC_APP">
  <img src="https://img.shields.io/badge/STAR_ON_GITHUB-DOC__APP-3EA3E1?style=for-the-badge&logo=github&logoColor=080D14&labelColor=080D14" alt="Star on GitHub" />
</a>

</div>
