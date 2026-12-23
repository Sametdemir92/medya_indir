# Medyaİndir

Sosyal medya bağlantılarını yapıştırarak veya diğer uygulamalardan **Paylaş** menüsüyle göndererek **video, ses (MP3/M4A) ve görsel/galeri** indirebilen, indirme öncesi kalite seçimi sunan Flutter Android uygulaması.

> **Sunucu gerektirmez:** Cihaz içi `youtubedl-android` (`yt-dlp` + `FFmpeg`) motoru ile tek APK olarak çalışır.

## Özellikler

- **Kalite Seçim Ekranı:** Video indirmeden önce çözünürlük (4K, 2K, 1080p, 720p, 480p, 360p), FPS, kodek (AV1/VP9/H.265/H.264), birleştirme bilgisi (`Video + Ses`) ve tahmini dosya boyutunu gösterir.
- **Sadece Ses İndirme:** `MP3` (320 / 192 / 128 kbps — FFmpeg dönüşümü) ve `M4A` (orijinal kalite).
- **Çoklu Görsel / Galeri (Carousel) Seçimi:** Çoklu fotoğraf veya karma video/fotoğraf gönderilerinde ızgara üzerinden seçim yapıp toplu indirme. Reddit galeri JSON ve OpenGraph (`og:image` / `og:video`) yedek ayrıştırıcısı içerir.
- **Paylaş Menüsü Entegrasyonu:** YouTube, Instagram, TikTok, X, Chrome vb. uygulamalardan **Paylaş → Medyaİndir** ile bağlantı doğrudan analiz edilir.
- **Panodan Otomatik Algılama:** Uygulamaya dönüldüğünde panodaki sosyal medya linkini üst banner olarak önerir.
- **Arka Plan İndirme & Bildirim:** Android Foreground Service ile canlı yüzde/hız/kalan süre bildirimi ve bildirimden **İptal** butonu.
- **Galeriye Kaydetme (`MediaStore`):** Videolar `Movies/MedyaIndir`, sesler `Music/MedyaIndir`, görseller `Pictures/MedyaIndir` klasörüne otomatik eklenir.
- **Uygulama İçi Önizleme:** Dahili video/ses oynatıcı (`video_player`) ve yakınlaştırılabilir görsel görüntüleyici (`InteractiveViewer`).
- **Motor Güncelleme:** Ayarlar ekranından `yt-dlp` çekirdeği uygulama içinden güncellenebilir.
- **Koyu / Açık / Sistem Teması** (Material 3).

## Mimari

- **Flutter UI (`lib/`):**
  - `models/media_models.dart` — Medya, format, galeri öğesi ve indirme kayıt modelleri
  - `services/media_engine_service.dart` — Platform bağımsız motor arayüzü (`MethodChannel` / `EventChannel`)
  - `services/storage_repository.dart` — Ayarlar (`shared_preferences`) ve JSON indirme geçmişi
  - `services/format_utils.dart` — Link ayrıştırma, platform algılama, boyut/süre/ETA biçimlendirme
  - `state/app_controller.dart` — İndirme yaşam döngüsü, pano/paylaşım akışı ve durum yönetimi
  - `widgets/quality_picker_sheet.dart` — Kalite ve çoklu galeri seçim ekranı
  - `screens/` — `HomeScreen`, `HistoryScreen`, `MediaPreviewScreen`, `SettingsScreen`, `MainShell`
- **Android Native (`android/app/src/main/kotlin/com/medyaindir/medya_indir/`):**
  - `MediaExtractor.kt` — `yt-dlp --dump-single-json` + doğrudan görsel / Reddit galeri / OpenGraph yedek ayrıştırıcı
  - `DownloadForegroundService.kt` — `yt-dlp` ve doğrudan HTTP görsel indirmelerini ön plan servisinde yürütür
  - `MediaStorePublisher.kt` — Android Scoped Storage (`MediaStore`) ile galeriye güvenli kayıt
  - `DownloadCancelReceiver.kt` — Bildirim iptal aksiyonu
  - `DownloadEventBus.kt` — Servis ↔ Flutter canlı ilerleme akışı
  - `MainActivity.kt` — `MethodChannel`, `EventChannel`, `ACTION_SEND` ve `FileProvider` köprüsü

> **Not (`youtubedl-android` sürüm seçimi):** `io.github.junkfood02.youtubedl-android:library:0.17.4` ve `ffmpeg:0.17.4` tercih edilmiştir. `ffmpeg:0.18.1` paketinde `librubberband.so` tarafından gereken `libc++_shared.so` dosyasının eksik olduğu doğrulandığından (upstream issue #369), kararlı `0.17.4` çifti kullanılmaktadır.

## Derleme ve Test

```bash
flutter pub get
flutter analyze
flutter test

# Debug APK (tüm mimariler)
flutter build apk --debug

# Boyutu küçültmek için mimari bazlı release APK
flutter build apk --release --split-per-abi
```

## iOS (`GitHub Actions` ile `.ipa` Derleme)

Uygulama Flutter tabanlıdır ve `MediaEngineService` soyutlaması sayesinde platforma göre motor seçer:
- **Android:** `NativeMediaEngineService` (`youtubedl-android` + `FFmpeg` — cihaz içi tam destek).
- **iOS:** `IosMediaEngineService` (doğrudan görsel/video linkleri, Reddit galerileri ve OpenGraph sayfalarını sunucusuz indirip **Dosyalar → Medyaİndir** klasörüne kaydeder; `YouTube/Instagram/TikTok` gibi platformlar için ileride uzak `yt-dlp` API eklenebilir).

Mac bilgisayarınız olmadan imzasız `.ipa` derlemek için [build-ios.yml](.github/workflows/build-ios.yml) workflow'u eklenmiştir:
1. GitHub deposunda **Actions → Build iOS IPA → Run workflow** butonuna tıklayın (veya `main` dalına `lib/` / `ios/` değişikliği push'layın).
2. İş tamamlandığında **Artifacts** bölümünden **`MedyaIndir-unsigned-ipa`** dosyasını indirin ve içindeki `MedyaIndir-unsigned.ipa` dosyasını çıkarın.
3. **AltStore**, **SideStore** veya **Sideloadly** ile iPhone'unuza yükleyin.

## Yasal Uyarı

Bu uygulama yalnızca kişisel kullanım ve indirme iznine sahip olduğunuz herkese açık içerikler içindir. Telif haklarına ve platform kullanım koşullarına uyulması kullanıcının sorumluluğundadır.
