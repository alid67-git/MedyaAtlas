import 'app_settings.dart';

/// Büyük sürüm notları (küçük ayar / hata düzeltmeleri tek satırda toplanır).
class VersionHistoryEntry {
  const VersionHistoryEntry({
    required this.version,
    required this.tr,
    required this.en,
    required this.de,
  });

  final String version;
  final String tr;
  final String en;
  final String de;

  String text(AppLang lang) => switch (lang) {
        AppLang.tr => tr,
        AppLang.en => en,
        AppLang.de => de,
      };
}

const versionHistory = <VersionHistoryEntry>[
  VersionHistoryEntry(
    version: '1.0.119',
    tr: 'iPhone TestFlight yeniden açık: Codemagic «iOS TestFlight» '
        'App Store Connect’teki son yapıdan büyük numara ile yükler.',
    en: 'iPhone TestFlight is on again: Codemagic «iOS TestFlight» uploads '
        'a build number higher than the last one on App Store Connect.',
    de: 'iPhone TestFlight ist wieder aktiv: Codemagic «iOS TestFlight» '
        'lädt eine höhere Build-Nummer als die letzte in App Store Connect.',
  ),
  VersionHistoryEntry(
    version: '1.0.118',
    tr: 'iPhone: uzun tarama kısa süre arka planda sürer; uygulamaya dönünce '
        'kaldığı yerden devam. Kaynaklar’da albüm/klasör seçimi netleştirildi.',
    en: 'iPhone: long scans keep going briefly in the background and resume '
        'on return. Clearer album/folder source buttons.',
    de: 'iPhone: lange Scans laufen kurz im Hintergrund weiter und setzen '
        'beim Zurückkehren fort. Klarere Alben-/Ordner-Buttons.',
  ),
  VersionHistoryEntry(
    version: '1.0.117',
    tr: 'iPhone: uygulama ikonu eski MedyaAtlas marka ikonuna döndü '
        '(Flutter varsayılanı kaldırıldı).',
    en: 'iPhone: restores the MedyaAtlas brand app icon '
        '(replaces the default Flutter logo).',
    de: 'iPhone: stellt das MedyaAtlas-Marken-App-Symbol wieder her '
        '(ersetzt das Flutter-Standardlogo).',
  ),
  VersionHistoryEntry(
    version: '1.0.115',
    tr: 'iPhone: ters/yan HEIC fotoğraflar düzeltilir. Kaynaklar’da '
        '«Tüm fotoğraflar»; Albümler listesinde de en üstte. Boş klasörler gizlenir.',
    en: 'iPhone: fixes upside-down/sideways HEIC photos. Sources adds '
        'All photos; empty Photos folders are hidden.',
    de: 'iPhone: korrigiert verdrehte HEIC-Fotos. Quellen: Alle Fotos; '
        'leere Fotoordner werden ausgeblendet.',
  ),
  VersionHistoryEntry(
    version: '1.0.114',
    tr: 'iPhone: Fotoğraflar albümleri ve klasörleri bütün olarak okunur. '
        'Kaynaklar → Albümler veya Fotoğraf klasörleri.',
    en: 'iPhone: Photos albums and folders can be read in full. '
        'Sources → Albums or Photo folders.',
    de: 'iPhone: Alben und Ordner in Fotos können vollständig gelesen werden. '
        'Quellen → Alben oder Fotoordner.',
  ),
  VersionHistoryEntry(
    version: '1.0.113',
    tr: 'iPhone TestFlight: harici disk / Dosyalar klasörü security-scoped '
        'erişim; «MP4 / foto seç» yedek yolu. HDD’deki videolar artık native '
        'uygulamada da taranabilir.',
    en: 'iPhone TestFlight: security-scoped Files/external-disk folder access '
        'plus «Pick MP4/photo» fallback so HDD videos work in the native app.',
    de: 'iPhone TestFlight: Security-Scoped Zugriff auf Dateien/externe Festplatte '
        'plus «MP4/Foto wählen» als Fallback für HDD-Videos in der nativen App.',
  ),
  VersionHistoryEntry(
    version: '1.0.112',
    tr: 'iOS App Store / TestFlight: Development Team + Codemagic App Store '
        'imzalama yapılandırması (Mac olmadan IPA).',
    en: 'iOS App Store / TestFlight: Development Team + Codemagic App Store '
        'signing config (IPA without a Mac).',
    de: 'iOS App Store / TestFlight: Development Team + Codemagic App-Store-'
        'Signatur (IPA ohne Mac).',
  ),
  VersionHistoryEntry(
    version: '1.0.111',
    tr: 'Web/iPhone klasör ekleme artık hızlı: dosya içeriği ve GPS okunmaz, '
        'yalnızca blob önizleme + indeks; GPS sonra «Yeniden dene». '
        'Önceki yol her dosyada head okuduğu için büyük disklerde çok yavaştı.',
    en: 'Web/iPhone folder add is now fast: no per-file content/GPS reads — '
        'blob preview + index only; GPS later via Retry. The old path read '
        'file heads for every item and crawled on large disks.',
    de: 'Web/iPhone-Ordner-Import jetzt schnell: kein Inhalt/GPS pro Datei — '
        'nur Blob-Vorschau + Index; GPS später über Erneut versuchen. Der alte '
        'Pfad las bei großen Disks jeden Dateikopf.',
  ),
  VersionHistoryEntry(
    version: '1.0.110',
    tr: 'iPhone klasör tarama: adım durumu (iOS listeliyor → ayrıştırma → ekleme), '
        'İptal artık hemen işler; tüm disk kökü yerine DCIM/GoPro uyarısı. '
        '750GB kök seçince Safari native listeleme uzun sürer — alt klasör seçin.',
    en: 'iPhone folder scan: step status (iOS listing → parse → add), Cancel '
        'responds immediately; warn to pick DCIM/GoPro not the whole disk root. '
        'A 750GB root makes Safari’s native listing very slow — pick a subfolder.',
    de: 'iPhone-Ordnerscan: Schrittstatus (iOS listet → parsen → hinzufügen), '
        'Abbrechen reagiert sofort; Warnung DCIM/GoPro statt ganzer Disk-Wurzel. '
        '750GB-Wurzel macht natives Safari-Listing sehr langsam — Unterordner wählen.',
  ),
  VersionHistoryEntry(
    version: '1.0.109',
    tr: 'Android derleme: AGP 9.1.1 + Gradle 9.5 (Flutter 3.50 minimum). '
        'Web 1.0.108’deki iPhone klasör/disk taraması aynı.',
    en: 'Android build: AGP 9.1.1 + Gradle 9.5 (Flutter 3.50 minimum). '
        'Same iPhone folder/disk scan as web 1.0.108.',
    de: 'Android-Build: AGP 9.1.1 + Gradle 9.5 (Flutter-3.50-Minimum). '
        'Gleicher iPhone Ordner/Disk-Scan wie Web 1.0.108.',
  ),
  VersionHistoryEntry(
    version: '1.0.108',
    tr: '1.0.107 derleme düzeltmesi: web’de eksik import; Android Gradle 9.3.1 '
        '(Flutter minimum). iPhone klasör/disk taraması bu sürümle yayında.',
    en: '1.0.107 build fix: missing web import; Android Gradle 9.3.1 (Flutter '
        'minimum). iPhone folder/disk scan ships in this release.',
    de: '1.0.107 Build-Fix: fehlender Web-Import; Android Gradle 9.3.1 '
        '(Flutter-Minimum). iPhone Ordner/Disk-Scan in dieser Version live.',
  ),
  VersionHistoryEntry(
    version: '1.0.107',
    tr: 'iPhone (Safari / Ana Ekran): Kaynaklar’a «Klasör / disk (Dosyalar)» '
        'eklendi — iOS 18.4+ Dosyalar seçicisiyle harici HDD/USB klasörü ve '
        'alt klasörleri tarayabilirsiniz; klasördeki GPX/KML de otomatik iz '
        'olarak alınır. (Takılınca otomatik değil; her seferinde klasör seçilir.)',
    en: 'iPhone (Safari / Home Screen): Sources now has “Folder / disk (Files)” — '
        'on iOS 18.4+ the Files picker can scan an external HDD/USB folder and '
        'subfolders; GPX/KML inside are imported as tracks automatically. '
        '(Not auto-on-plug; you pick the folder each time.)',
    de: 'iPhone (Safari / Home-Bildschirm): Quellen haben „Ordner / Disk (Dateien)“ — '
        'unter iOS 18.4+ kann der Dateien-Dialog externe HDD/USB-Ordner inkl. '
        'Unterordner scannen; GPX/KML darin werden automatisch als Tracks '
        'übernommen. (Nicht automatisch beim Anstecken; Ordner jeweils wählen.)',
  ),
  VersionHistoryEntry(
    version: '1.0.106',
    tr: 'Performans: küçük pin/grid önizlemeleri artık tam çözünürlük yerine '
        'küçültülmüş decode ediliyor — binlerce medyalı kütüphanede bellek '
        've takılma riskini düşürür. Haritada gezinirken (pan) ısı pinleri '
        'artık tüm ekranı değil, yalnızca kendi dar katmanını yeniden '
        'çiziyor.',
    en: 'Performance: small pin/grid thumbnails now decode at a reduced '
        'size instead of full resolution - cuts memory and jank risk in '
        'large libraries. Panning the map now only redraws the heat-pin '
        'layer itself, not the whole screen.',
    de: 'Performance: Kleine Pin-/Grid-Vorschauen werden jetzt verkleinert '
        'statt in voller Auflösung dekodiert - reduziert Speicher- und '
        'Ruckelrisiko bei großen Bibliotheken. Beim Verschieben der Karte '
        'wird nur noch die Wärme-Pin-Ebene neu gezeichnet, nicht der ganze '
        'Bildschirm.',
  ),
  VersionHistoryEntry(
    version: '1.0.105',
    tr: 'Açılıştaki otomatik güncelleme kontrolü artık tamamen sessiz: yeni '
        'bir sürüm bulunca "Güncelleme var, ister misin?" diye sormadan '
        'direkt indirip uyguluyor (Android\'de kurulum anında Android\'in '
        'kendi kurulum onay ekranı yine de çıkar - bunu hiçbir uygulama '
        'atlayamaz). Ayarlar\'daki elle "Güncellemeleri kontrol et" hâlâ '
        'soruyor.',
    en: 'The automatic launch-time update check is now fully silent: when '
        'it finds a newer version, it downloads and applies it right away '
        'instead of asking "Update available, install it?" (on Android, '
        'the system\'s own install-confirmation screen still appears - no '
        'app can skip that). The manual "Check for updates" in Settings '
        'still asks first.',
    de: 'Die automatische Update-Prüfung beim Start ist jetzt völlig '
        'lautlos: Wird eine neuere Version gefunden, wird sie sofort '
        'heruntergeladen und angewendet, statt zu fragen "Update '
        'verfügbar, installieren?" (unter Android erscheint weiterhin der '
        'systemeigene Installationsbestätigungsbildschirm - das kann keine '
        'App umgehen). Die manuelle "Nach Updates suchen" in den '
        'Einstellungen fragt weiterhin zuerst.',
  ),
  VersionHistoryEntry(
    version: '1.0.104',
    tr: 'Web 404 düzeltmesi: GitHub Pages site kapalıyken resmi Actions dağıtımı düşüyordu. Artık gh-pages dalına yayınlanıyor ve workflow siteyi yeniden açmayı deniyor.',
    en: 'Web 404 fix: official Actions deploy failed while GitHub Pages was disabled. Now publishes to the gh-pages branch and the workflow tries to re-enable the site.',
    de: 'Web-404-Fix: Offizielles Actions-Deploy scheiterte, solange GitHub Pages deaktiviert war. Jetzt Veröffentlichung auf gh-pages; der Workflow versucht, die Site wieder zu aktivieren.',
  ),
  VersionHistoryEntry(
    version: '1.0.103',
    tr: 'Web (GitHub Pages) yeniden yayınlandı: site kapalı kaldığı için 404 veriyordu — resmi Pages dağıtımıyla açılıyor.',
    en: 'Web (GitHub Pages) republished: the site was disabled and returned 404 — now deployed with the official Pages action.',
    de: 'Web (GitHub Pages) neu veröffentlicht: Die Site war deaktiviert und lieferte 404 — jetzt mit der offiziellen Pages-Aktion.',
  ),
  VersionHistoryEntry(
    version: '1.0.102',
    tr: 'GPX/KML içe aktarma bazen sessizce hiçbir şey yapmıyordu: tarayıcının '
        'dosya seçme penceresinde "cancel" olayı, gerçekten bir dosya seçilmiş '
        'olsa bile "change" olayından önce tetiklenebiliyordu; bu da seçimi '
        'sessizce "hiçbir şey seçilmedi" sayıp yutuyordu. Artık sabit bir '
        'gecikme yerine, gerçek seçim gelene kadar (en fazla ~2sn) kontrol '
        'tekrarlanıyor.',
    en: 'GPX/KML import sometimes silently did nothing: the browser\'s file '
        'picker could fire its "cancel" event before the real "change" event '
        'even when a file was actually picked, silently swallowing the '
        'selection as "nothing chosen". Now it keeps re-checking (up to ~2s) '
        'until the real selection arrives instead of guessing a fixed delay.',
    de: 'Der GPX/KML-Import tat manchmal stillschweigend nichts: Der '
        '"cancel"-Event des Datei-Dialogs im Browser konnte vor dem echten '
        '"change"-Event ausgelöst werden, selbst wenn tatsächlich eine Datei '
        'ausgewählt wurde, wodurch die Auswahl stillschweigend als "nichts '
        'gewählt" verworfen wurde. Jetzt wird so lange erneut geprüft (bis zu '
        '~2s), bis die echte Auswahl eintrifft, statt eine feste Verzögerung '
        'zu raten.',
  ),
  VersionHistoryEntry(
    version: '1.0.101',
    tr: 'Zorunlu güncelleme kilit ekranı kaldırıldı — artık her güncelleme RideAtlas tarzı: tek seferlik "Güncelleme var" sorusu, ardından indirme arka planda sürerken haritayı hiç kilitlemiyor. İndirme yüzdesi artık alttaki durum çubuğunda görünüyor.',
    en: 'Removed the mandatory-update lock screen — every update is now RideAtlas-style: a one-time "Update available" prompt, then the download runs in the background without ever locking the map. Download percentage now shows in the bottom status chip.',
    de: 'Der Sperrbildschirm für Pflicht-Updates wurde entfernt — jedes Update läuft jetzt im RideAtlas-Stil: eine einmalige Abfrage "Update verfügbar", danach läuft der Download im Hintergrund, ohne die Karte zu sperren. Der Download-Prozentsatz erscheint jetzt im unteren Statuschip.',
  ),
  VersionHistoryEntry(
    version: '1.0.100',
    tr: 'En uzak zoom artık ekran genişliğine tam dünyayı (360°) sığdırıyor — gerekirse kutuplar üstten/alttan kesilir. Bu zoom’da sağa-sola kaydırma yine açık (önce yakınlaştırma şart değil).',
    en: 'Max zoom-out now fits the full world width (360°) to the screen — poles may be cropped top/bottom if needed. Panning left/right stays enabled at that zoom (no need to zoom in first).',
    de: 'Maximaler Zoom-out passt jetzt die volle Weltbreite (360°) auf den Bildschirm — Pole können oben/unten beschnitten werden. Schwenken links/rechts bleibt auf diesem Zoom möglich (kein vorheriges Reinzoomen nötig).',
  ),
  VersionHistoryEntry(
    version: '1.0.99',
    tr: 'Pine tıklayınca önizleme artık yalnızca o kümenin birkaç medyasını değil, o an haritada görünen TÜM medyayı listeliyor (harita görünümü bozulmadan).',
    en: 'Tapping a pin now previews ALL media currently visible on the map, not just the few items in that cluster — without zooming the map away.',
    de: 'Tippen auf einen Pin zeigt jetzt ALLE aktuell auf der Karte sichtbaren Medien in der Vorschau, nicht nur die wenigen des Clusters — ohne die Karte wegzuzoomen.',
  ),
  VersionHistoryEntry(
    version: '1.0.98',
    tr: 'Güncelleme: kurulum ekranı açılınca eski süreç artık tamamen kapanıyor (görev listesinden de silinir). Harita en uzak zoom’da sürüklenince uçlarda takılıp zıplama hissi giderildi — tek dünya ortalanır, pan kilitlenir; yakınlaşınca yine kaydırılabilir.',
    en: 'Update: when the installer opens, the old process now fully exits (also removed from recents). At max zoom-out, edge pan jitter is gone — the single world stays centered and panning locks until you zoom back in.',
    de: 'Update: Beim Öffnen des Installers beendet sich der alte Prozess jetzt vollständig (auch aus den Letzten Apps). Beim maximalen Herauszoomen kein Kanten-Ruckeln mehr — die eine Welt bleibt zentriert, Schwenken ist gesperrt bis zum Reinzoomen.',
  ),
  VersionHistoryEntry(
    version: '1.0.97',
    tr: 'İz ismi etiketi ekran kenarında kesiliyordu — artık ekran içinde kalacak şekilde kaydırılıyor.',
    en: 'Track name labels were clipped at the screen edge — they now stay fully inside the viewport.',
    de: 'Track-Namensschilder wurden am Bildschirmrand abgeschnitten — sie bleiben jetzt vollständig im sichtbaren Bereich.',
  ),
  VersionHistoryEntry(
    version: '1.0.96',
    tr: 'Haritayı küçültünce yan yana birden fazla dünya açılması engellendi — en uzak zoom artık ekranın sığdırabildiği tek dünyanın tamamı. "Sığdır" da aynı tek-dünya tabanına saygı duyuyor.',
    en: 'Pinching out no longer tiles multiple worlds side by side — the farthest zoom is now exactly one full world that fits the screen. "Fit all" respects that same single-world floor.',
    de: 'Herauszoomen zeigt keine mehreren Welten nebeneinander mehr — der weiteste Zoom ist genau eine volle Welt, die auf den Bildschirm passt. „Alles einpassen“ respektiert dieselbe Ein-Welt-Untergrenze.',
  ),
  VersionHistoryEntry(
    version: '1.0.95',
    tr: '"Sığdır" tuşu dünya kenar-kısıtı yüzünden geniş yayılan iz/medyayı (ör. Amerika + Tayland) dikey telefonda hiç sığdıramıyordu — kamera artık yalnızca merkezi dünyada tutuyor; tüm görünür iz ve medya tek bakışta sığdırılıyor.',
    en: '"Fit all" could not fit widely spread tracks/media (e.g. America + Thailand) on a tall phone because the world edge constraint blocked the required zoom-out — the camera now only keeps its center in the world, so every visible track and media item fits in one view.',
    de: '"Alles einpassen" konnte weit verstreute Tracks/Medien (z. B. Amerika + Thailand) auf einem hohen Telefon nicht einpassen, weil die Welt-Randbegrenzung den nötigen Zoom-out blockierte — die Kamera hält jetzt nur noch ihren Mittelpunkt in der Welt, sodass alle sichtbaren Tracks und Medien in eine Ansicht passen.',
  ),
  VersionHistoryEntry(
    version: '1.0.94',
    tr: 'Android güncellemesi: kurulum ekranı açıldıktan sonra eski süreç artık kendini kapatıyor — eskisine geri dönülmüyor. "Sığdır" tuşu, harita zaten hedefteyken de reddedilmiş sayıp anlamsızca tüm dünyaya zumluyordu — düzeltildi. İz artık sadece rozetinden değil, çizginin herhangi bir noktasından da isim etiketini açıp kapatıyor. Bir pine tıklayınca önizleme, tıklanan tek medya yerine o an haritada gözüken TÜM medyayla açılıyor; önizleme kapanınca harita, küme için zumlamadan önceki hâline dönüyor.',
    en: 'Android update: after the installer opens, the old process now closes itself instead of leaving you back in the stale version. "Fit all" was treating an already-on-target map as a rejection and zooming out to the whole world for no reason — fixed. Tracks now toggle their name label from any point along the line, not just the small badge. Tapping a pin now opens the preview with ALL media currently visible on the map, not just the one tapped; closing the preview returns the map to its view from before it zoomed into that cluster.',
    de: 'Android-Update: Nach dem Öffnen des Installers beendet sich der alte Prozess jetzt selbst, statt in der alten Version zu bleiben. "Alles einpassen" behandelte eine bereits am Ziel befindliche Karte fälschlich als abgelehnt und zoomte grundlos auf die ganze Welt — behoben. Tracks zeigen ihr Namensschild jetzt bei Tipp auf einen beliebigen Punkt der Linie, nicht nur auf das kleine Abzeichen. Tippen auf einen Pin öffnet die Vorschau jetzt mit ALLEN aktuell auf der Karte sichtbaren Medien statt nur dem angetippten; beim Schließen kehrt die Karte zur Ansicht vor dem Einzoomen in den Cluster zurück.',
  ),
  VersionHistoryEntry(
    version: '1.0.93',
    tr: '"Sığdır" geniş enlem/boylam yayılımında (ör. Amerika + Tayland + Avrupa) dar telefon ekranında ortalıyor ama kenarlardaki izleri dışarıda bırakıyordu — enlemi dünya sınırında tutan zoom, boylamı sığdırmak için gerekenden daha yakın kalıyordu. İdeal sığdırma reddedilirse artık her noktayı kapsayan tüm-dünya görünümüne düşüyor.',
    en: '"Fit all" on a very wide spread (e.g. America + Thailand + Europe) centered on a narrow phone screen but left the edge tracks out of view — the zoom that kept latitude within world bounds stayed too close-in to also fit the longitude spread. When the ideal fit is rejected it now falls back to a whole-world view that always covers every point.',
    de: '"Alles einpassen" bei sehr weiter Streuung (z. B. Amerika + Thailand + Europa) zentrierte auf einem schmalen Telefonbildschirm, ließ aber die Tracks am Rand außen vor — der Zoom, der die Breite innerhalb der Weltgrenzen hielt, blieb zu nah, um auch die Längengrad-Streuung einzupassen. Wird die ideale Einpassung abgelehnt, fällt es jetzt auf eine Weltansicht zurück, die immer jeden Punkt abdeckt.',
  ),
  VersionHistoryEntry(
    version: '1.0.92',
    tr: 'Güncelleme: kurulumdan dönünce aynı sürümü tekrar tekrar önermiyordu; her zaman doğrudan en son APK (ara sürüm yok).',
    en: 'Updates: no more re-prompting the same version after install; always jumps straight to the latest APK (skips intermediates).',
    de: 'Updates: dieselbe Version nach der Installation nicht erneut anbieten; immer direkt die neueste APK (Zwischenversionen überspringen).',
  ),
  VersionHistoryEntry(
    version: '1.0.91',
    tr: 'Zum / sığdır ikonu: dünya-kısıtı ideal zoom’u reddedince harita hiç kıpırdamıyordu — artık en uygun zoom’a düşüp yine sığdırıyor.',
    en: 'Fit/zoom icon: when the world-repeat guard rejected the ideal zoom the map did nothing — now climbs to the nearest allowed zoom and still fits.',
    de: 'Einpassen/Zoom: Wenn die Welt-Wiederholungsbegrenzung den Idealzoom ablehnte, bewegte sich die Karte nicht — jetzt zum nächsten erlaubten Zoom und trotzdem einpassen.',
  ),
  VersionHistoryEntry(
    version: '1.0.90',
    tr: 'Uygulama adı yeniden MediaAtlas oldu. İz çizgisindeki aşırı ekran-üstü sadeleştirme (2.5→0.4) dağ geçidi gibi virajlı yollarda köşeleri kesip yolu takip etmeyen kaba bir çizgi bırakıyordu — düzeltildi. Görüntüleyicide fotoğraf/video silme tuşu eklendi. İz rozetine tıklayınca ismi bir etiket kutusunda gösterir, tekrar tıklayınca gizler. Medya/iz/konum/tür açılır kutuları artık dışarıya tıklayınca kapanıyor.',
    en: 'App name is MediaAtlas again. Track lines had overly aggressive on-screen simplification (2.5→0.4) that cut corners on winding roads like mountain passes into a blocky line not following the road — fixed. Added a delete button in the media viewer. Tapping a track badge now shows its name in a label; tapping again hides it. The media/track/location/kind dropdown panels now close on an outside tap.',
    de: 'Der App-Name ist wieder MediaAtlas. Die Bildschirm-Vereinfachung der Track-Linien war zu aggressiv (2.5→0.4) und schnitt bei kurvenreichen Straßen wie Bergpässen Ecken ab, sodass die Linie der Straße nicht folgte — behoben. Lösch-Button im Medienbetrachter hinzugefügt. Tippen auf ein Track-Abzeichen zeigt jetzt den Namen in einem Label; erneutes Tippen blendet ihn aus. Die Dropdown-Felder für Medien/Tracks/Standort/Art schließen sich jetzt bei einem Tipp außerhalb.',
  ),
  VersionHistoryEntry(
    version: '1.0.89',
    tr: '"Sığdır" hâlâ dünya çapında yayılan veriyi tam gösteremiyordu: büyük dolgu (özellikle üst boşluk), dünya-tekrarını önleyen kısıtla çakışıp gereken uzaklaşmayı engelliyordu. Sınırlar zaten dünya ölçeğine yakınsa dolgu otomatik azalıyor.',
    en: '"Fit all" still couldn\'t fully show world-spanning data: the large padding (especially the top gap) conflicted with the world-repeat guard, blocking the zoom-out it needed. Padding now shrinks automatically when the bounds are already near world scale.',
    de: '"Alles einpassen" zeigte weltweit verteilte Daten immer noch nicht vollständig: der große Abstand (besonders oben) kollidierte mit dem Schutz gegen Weltwiederholung und blockierte das nötige Herauszoomen. Abstand schrumpft jetzt automatisch, wenn die Grenzen schon Weltmaßstab haben.',
  ),
  VersionHistoryEntry(
    version: '1.0.88',
    tr: '"Sığdır", dünya çapında yayılan izleri (ör. Amerika + Tayland + Avrupa) tam gösteremiyordu — 1.0.84\'te dünya tekrarını önlemek için eklenen sabit minZoom, gereken düşük zoom\'u engelliyordu. Kaldırıldı.',
    en: '"Fit all" couldn\'t show tracks spread across the whole world (e.g. America + Thailand + Europe) - the fixed minZoom added in 1.0.84 to stop the world repeating was blocking the lower zoom that fit needed. Removed.',
    de: '"Alles einpassen" konnte weltweit verteilte Tracks (z. B. Amerika + Thailand + Europa) nicht vollständig zeigen — der in 1.0.84 gegen die Weltwiederholung hinzugefügte feste minZoom blockierte den dafür nötigen niedrigeren Zoom. Entfernt.',
  ),
  VersionHistoryEntry(
    version: '1.0.87',
    tr: 'Çok sayıda iz açıkken hepsi aynı renkti — artık her iz farklı, birbirinden ayırt edilebilir bir renk alıyor.',
    en: 'With many tracks visible, they all had the same color — each track now gets a distinct, easy-to-tell-apart color.',
    de: 'Bei vielen sichtbaren Tracks hatten alle dieselbe Farbe — jeder Track bekommt jetzt eine eigene, gut unterscheidbare Farbe.',
  ),
  VersionHistoryEntry(
    version: '1.0.86',
    tr: 'İz çizimi çok kaba kalıyordu: haritanın kendi katmanı, 30 iz açıkken tavanı 500 noktaya kadar düşürüyordu (eski kaba algoritmayla aynı sonuç). O ikinci sınırlama kaldırıldı — RideAtlas gibi tek sadeleştirme katmanı kaldı.',
    en: 'Track lines were still very coarse: the map\'s own display layer was capping each track down to as low as 500 points when many tracks were visible at once (same result as the old crude algorithm). Removed that second cap — one simplification layer now, like RideAtlas.',
    de: 'Track-Linien blieben sehr grob: Die eigene Anzeigeebene der Karte begrenzte jeden Track bei vielen sichtbaren Tracks auf bis zu 500 Punkte (gleiches Ergebnis wie der alte grobe Algorithmus). Diese zweite Begrenzung entfernt — jetzt nur noch eine Vereinfachungsebene wie bei RideAtlas.',
  ),
  VersionHistoryEntry(
    version: '1.0.85',
    tr: 'iPhone\'da GPX/KML seçiciyi açınca gereksiz "Fotoğraf Kitaplığı" / "Video Çek" seçenekleri çıkıyordu — artık sadece dosya seçici geliyor.',
    en: 'Opening the GPX/KML picker on iPhone showed unnecessary "Photo Library" / "Take Photo or Video" options — now only the file browser opens.',
    de: 'Der GPX/KML-Dateiauswähler auf dem iPhone zeigte unnötige Optionen „Fotomediathek" / „Foto oder Video aufnehmen" — jetzt öffnet sich nur die Dateiauswahl.',
  ),
  VersionHistoryEntry(
    version: '1.0.84',
    tr: 'Haritayı çok küçültünce dünya yan yana tekrar tekrar çıkıyordu — artık tek dünyada kilitli.',
    en: 'Zooming the map way out repeated the world side by side — now locked to a single world view.',
    de: 'Beim starken Herauszoomen wiederholte sich die Welt nebeneinander — jetzt auf eine einzelne Weltansicht begrenzt.',
  ),
  VersionHistoryEntry(
    version: '1.0.83',
    tr: 'İz çizimi RideAtlas gibi köşe koruyarak inceltiliyor (sabit indeks-adımı köşeleri siliyordu); pan/zoom sırasında yeniden çizilmiyor (iz listesi değişmedikçe).',
    en: 'Track lines now thin RideAtlas-style, keeping corners (fixed-step decimation was erasing them); no longer rebuilt during pan/zoom (only when the track set itself changes).',
    de: 'Track-Linien dünnen jetzt wie RideAtlas aus, Ecken bleiben erhalten (festes Indexraster löschte sie); kein Neuzeichnen bei Pan/Zoom (nur wenn sich die Track-Liste ändert).',
  ),
  VersionHistoryEntry(
    version: '1.0.82',
    tr: '1.0.67–1.0.81 arası geri alındı (3D dünya, pin stilleri, ekran ortası şerit vb.) — yavaşlık ve gerek duyulmaması nedeniyle 1.0.66 tabanına dönüldü.',
    en: 'Reverted 1.0.67–1.0.81 (3D globe, pin styles, media strip, etc.) — rolled back to the 1.0.66 baseline due to slowness and no longer being needed.',
    de: '1.0.67–1.0.81 zurückgesetzt (3D-Globus, Pin-Stile, Medienleiste usw.) — wegen Verlangsamung und Nichtbedarf auf 1.0.66-Basis zurückgekehrt.',
  ),
  VersionHistoryEntry(
    version: '1.0.66',
    tr: 'Harita pan/zoom kilitlenmesi: ısı pinleri hareket sırasında gizlenir; izler sadeleştirildi.',
    en: 'Map pan/zoom freeze: hide heat pins while moving; lighter track polylines.',
    de: 'Karten-Pan/Zoom-Freeze: Heat-Pins beim Bewegen aus; leichtere Track-Linien.',
  ),
  VersionHistoryEntry(
    version: '1.0.65',
    tr: 'Telefon tarama özeti: Konumluları / Konumsuzları Göster; rapor açık kalır.',
    en: 'Phone scan report: Show Located / Show Missing; report stays open.',
    de: 'Telefon-Scan-Bericht: Mit / Ohne Standort zeigen; Bericht bleibt offen.',
  ),
  VersionHistoryEntry(
    version: '1.0.64',
    tr: 'Telefonda GX012490 gibi GoPro bölüm adları + .THM: GoPro ve derin GPMF GPS.',
    en: 'Phone GX012490-style GoPro chapter names: GoPro kind + deep GPMF GPS.',
    de: 'Telefon GX012490 GoPro-Kapitelnamen: GoPro-Art + tiefes GPMF-GPS.',
  ),
  VersionHistoryEntry(
    version: '1.0.63',
    tr: 'Web deploy düzeltmesi; GPS arka planda harita açık; güncelleme metni sade; eski sürüm kapanır.',
    en: 'Web deploy fix; map live during GPS retry; simpler update text; old app exits.',
    de: 'Web-Deploy-Fix; Karte bei GPS-Retry live; kürzerer Update-Text; alte App beendet.',
  ),
  VersionHistoryEntry(
    version: '1.0.62',
    tr: 'İz sırası yalnızca GPX/KML rota zamanına göre; yükleme tarihi kullanılmaz.',
    en: 'Track order uses GPX/KML route time only; import date ignored.',
    de: 'Track-Reihenfolge nur nach GPX/KML-Routenzeit; Importdatum ignoriert.',
  ),
  VersionHistoryEntry(
    version: '1.0.61',
    tr: 'Eski yumuşak ısı haritası geri; rota rozeti küçük ve lekelerin üstünde.',
    en: 'Restored soft heat blobs; smaller route badge above heat markers.',
    de: 'Weiche Heat-Blobs zurück; kleineres Routen-Badge über Heat-Markern.',
  ),
  VersionHistoryEntry(
    version: '1.0.60',
    tr: 'İzler listesi: rota tarihine göre yeniden eskiye (GPX saati).',
    en: 'Tracks list: newest-to-oldest by route date (GPX time).',
    de: 'Track-Liste: nach Routendatum absteigend (GPX-Zeit).',
  ),
  VersionHistoryEntry(
    version: '1.0.59',
    tr: 'Android DJI: galeri .SRT GPS + HEVC oynatma düzeltmesi.',
    en: 'Android DJI: gallery .SRT GPS + HEVC playback fix.',
    de: 'Android DJI: Galerie-.SRT-GPS + HEVC-Wiedergabe.',
  ),
  VersionHistoryEntry(
    version: '1.0.58',
    tr: 'Konumum düzeltmesi; açılışta hafif telefon taraması + özet; «yeni medya bulundu».',
    en: 'My-location fix; startup light phone scan + summary; «new media found» copy.',
    de: 'Standort-Fix; leichter Start-Scan + Zusammenfassung; «neue Medien» Text.',
  ),
  VersionHistoryEntry(
    version: '1.0.57',
    tr: 'İzler listesi: en son kayıt edilen üstte.',
    en: 'Tracks list: newest registered first.',
    de: 'Track-Liste: neueste Registrierung oben.',
  ),
  VersionHistoryEntry(
    version: '1.0.56',
    tr: 'Güncelleme arka planda + uyarı; harita küme önbelleği / iz sadeleştirme (ANR).',
    en: 'Background update + banner; map cluster cache / track downsample (ANR).',
    de: 'Update im Hintergrund + Hinweis; Cluster-Cache / Track-Downsample (ANR).',
  ),
  VersionHistoryEntry(
    version: '1.0.55',
    tr: 'GPS yeniden dene arka planda + rapor; GX telefon videosu (yanlış GoPro düzeltmesi); tarama hızlandı.',
    en: 'GPS retry in background + report; GX phone videos (not false GoPro); faster scan.',
    de: 'GPS-Retry im Hintergrund + Bericht; GX-Handyvideos (kein falsches GoPro); schneller Scan.',
  ),
  VersionHistoryEntry(
    version: '1.0.54',
    tr: 'Güncelleme diyaloğu: Sizin / Güncel sürüm; uzun açıklama kaldırıldı.',
    en: 'Update dialog: Yours / Latest versions; drop long copy.',
    de: 'Update-Dialog: Ihre / Aktuelle Version; langer Text weg.',
  ),
  VersionHistoryEntry(
    version: '1.0.53',
    tr: 'Birleşik: uygulama içi video; hızlı telefon tarama; Tamam özeti; konumum; kümede yana kaydırma.',
    en: 'Combined: in-app video; fast phone scan; OK summary; my location; cluster swipe.',
    de: 'Kombi: In-App-Video; schneller Telefonscan; OK-Zusammenfassung; Standort; Cluster-Wischen.',
  ),
  VersionHistoryEntry(
    version: '1.0.52',
    tr: 'Tüm telefon: kayıtlı atla + GPS; özet Tamam; izler dışarı tık; GPX≠galeri; konumum butonu.',
    en: 'Whole phone skip+GPS; OK dialog; tracks outside-tap; GPX≠gallery; my-location button.',
    de: 'Telefon skip+GPS; OK-Dialog; Spuren Außentipp; GPX≠Galerie; Mein-Standort-Button.',
  ),
  VersionHistoryEntry(
    version: '1.0.51',
    tr: 'Android: telefon videoları content URI ile uygulama içinde; codec olmazsa sistem oynatıcı.',
    en: 'Android: play phone videos in-app via content URI; system player if codec fails.',
    de: 'Android: Telefonvideos per content URI in-App; Systemplayer bei Codec-Fehler.',
  ),
  VersionHistoryEntry(
    version: '1.0.50',
    tr: 'Çoklu GPX; seçici already_active düzeltmesi; izler haritada adım adım; yinelenen rota uyarısı 1 sn.',
    en: 'Multi GPX; fix picker already_active; progressive map add; 1s duplicate toast.',
    de: 'Mehrere GPX; already_active behoben; schrittweise Karte; 1s Duplikat-Hinweis.',
  ),
  VersionHistoryEntry(
    version: '1.0.49',
    tr: 'Drive ≠ Google Foto netleştirildi; OAuth yoksa kısa yardım; Foto için Tüm telefon.',
    en: 'Clarify Drive ≠ Google Photos; short OAuth help; use Whole phone for Photos.',
    de: 'Drive ≠ Google Fotos klar; kurze OAuth-Hilfe; Fotos = Ganzes Telefon.',
  ),
  VersionHistoryEntry(
    version: '1.0.48',
    tr: 'İz üstü medya: 2.5 km + segment; zaman (±2s) ile GPS’siz GoPro yerleştirilir.',
    en: 'On-track media: 2.5 km + segments; time (±2h) places GPS-less GoPros.',
    de: 'Medien auf Spur: 2,5 km + Segmente; Zeit (±2h) platziert GoPros ohne GPS.',
  ),
  VersionHistoryEntry(
    version: '1.0.47',
    tr: 'İz kutusu=harita; Tümü yeterli; küçük net pinler; iz üzerindeki / gizle medya.',
    en: 'Track checkbox=map; All only; smaller pins; media on-track / hide filters.',
    de: 'Spur-Checkbox=Karte; nur Alle; kleinere Pins; Medien auf Spur / ausblenden.',
  ),
  VersionHistoryEntry(
    version: '1.0.46',
    tr: 'Harita kaydır/zoom: izler pan sırasında yeniden çizilmez (RideAtlas gibi ANR yok).',
    en: 'Map pan/zoom: tracks not rebuilt during gestures (no ANR, like RideAtlas).',
    de: 'Karte schwenken/zoomen: Spuren nicht neu gebaut (kein ANR, wie RideAtlas).',
  ),
  VersionHistoryEntry(
    version: '1.0.45',
    tr: 'GPS yeniden dene: arka planda (ANR yok); GoPro dosya sonu GPMF; tür chip’leriyle ayrı tara.',
    en: 'GPS retry: background (no ANR); GoPro end-of-file GPMF; per-kind via chips.',
    de: 'GPS-Retry: Hintergrund (kein ANR); GoPro GPMF am Dateiende; je Typ per Chip.',
  ),
  VersionHistoryEntry(
    version: '1.0.44',
    tr: 'Sığdır: kuzey yukarı + tam ekran; izler küçük zoom’da kalın çizgi + rozet.',
    en: 'Fit-all: north-up + fill screen; tracks thick + badge at low zoom.',
    de: 'Einpassen: Norden oben; Spuren bei Zoom-out dick + Badge.',
  ),
  VersionHistoryEntry(
    version: '1.0.43',
    tr: 'Yeniden tara çift ekleme yok: sabit telefon kaynağı + asset id anahtarı.',
    en: 'Rescan no longer doubles media: stable phone source + asset-id key.',
    de: 'Neu-Scan verdoppelt Medien nicht: stabile Telefon-Quelle + Asset-ID.',
  ),
  VersionHistoryEntry(
    version: '1.0.42',
    tr: 'İptal tuşu: dilimli okuma + sık kontrol — gecikme azalır; belirgin İptal butonu.',
    en: 'Cancel: chunked reads + frequent checks — less delay; clearer Cancel button.',
    de: 'Abbruch: stückweises Lesen + häufige Checks — weniger Verzögerung.',
  ),
  VersionHistoryEntry(
    version: '1.0.41',
    tr: 'GPS yeniden dene: denenmişleri atlar (ANR yok); yeniden tara yalnızca yenileri; iptal hızlı; zorunlu güncelleme kapalı.',
    en: 'GPS retry skips already-tried (no ANR); rescan only new; faster cancel; force-update off.',
    de: 'GPS-Retry überspringt Geprüfte (kein ANR); Neu-Scan nur neue; schneller Abbruch; Zwangsupdate aus.',
  ),
  VersionHistoryEntry(
    version: '1.0.40',
    tr: 'Uzantısız Drive GPX’leri tanır (iPhone+Android); içerikten parse.',
    en: 'Recognizes extensionless Drive GPX (iPhone+Android); parse by content.',
    de: 'Erkennt GPX ohne Endung (Drive) auf iPhone+Android; Inhalt-Parse.',
  ),
  VersionHistoryEntry(
    version: '1.0.39',
    tr: 'GPX: Galeri değil Dosyalar; Android/iPhone medya butonları ayrıldı; net hata metni.',
    en: 'GPX: Files not Gallery; Android/iPhone media buttons split; clearer errors.',
    de: 'GPX: Dateien statt Galerie; Android/iPhone-Medien getrennt; klare Fehler.',
  ),
  VersionHistoryEntry(
    version: '1.0.38',
    tr: 'İzler menüsü: çoklu seçim (biri/hepsi); büyük GPX okuma + doğru hata mesajı.',
    en: 'Tracks menu: multi-select (one/all); large GPX read + honest error messages.',
    de: 'Spur-Menü: Mehrfachauswahl; große GPX-Dateien + klare Fehlermeldungen.',
  ),
  VersionHistoryEntry(
    version: '1.0.37',
    tr: 'Güncelleme ekranı: tam ekran büyük yüzde (RideAtlas/GPX tarzı).',
    en: 'Update screen: full-screen large percent (RideAtlas/GPX style).',
    de: 'Update-Bildschirm: großer Prozentwert im Vollbild (RideAtlas/GPX-Stil).',
  ),
  VersionHistoryEntry(
    version: '1.0.36',
    tr: 'Tek tuş güncelleme: ara sürüm yok, doğrudan en son APK; indirmede yüzde gösterilir.',
    en: 'One-tap update: jump straight to latest APK (no intermediate versions); download shows %.',
    de: 'Ein-Tipp-Update: direkt neueste APK (keine Zwischenversionen); Download zeigt %.',
  ),
  VersionHistoryEntry(
    version: '1.0.35',
    tr: 'Sabit indirme: android-latest/MedyaAtlas.apk; web aynı adrese yazılır (sürüm klasörü yok).',
    en: 'Stable download: android-latest/MedyaAtlas.apk; web overwrites same URL (no version folders).',
    de: 'Fester Download: android-latest/MedyaAtlas.apk; Web überschreibt dieselbe URL.',
  ),
  VersionHistoryEntry(
    version: '1.0.34',
    tr: 'GPX seçicide yalnızca Dosyalar (galeri/kamera yok); web videolar uygulama içinde oynar.',
    en: 'GPX picker shows Files only (no gallery/camera); web videos play in-app.',
    de: 'GPX-Auswahl nur Dateien (keine Galerie/Kamera); Web-Videos in der App.',
  ),
  VersionHistoryEntry(
    version: '1.0.33',
    tr: 'GPX/KML seçici düzeltmesi (özellikle iPhone Safari); dosya filtresi engeli kaldırıldı.',
    en: 'GPX/KML picker fix (esp. iPhone Safari); no longer blocked by file filters.',
    de: 'GPX/KML-Auswahl korrigiert (bes. iPhone Safari); Dateifilter blockiert nicht mehr.',
  ),
  VersionHistoryEntry(
    version: '1.0.32',
    tr: 'GPX/KML/KMZ iz yükleme; kaynaklar: Klasör, Galeri, Tüm telefon, Google Drive.',
    en: 'GPX/KML/KMZ track import; sources: Folder, Gallery, Whole phone, Google Drive.',
    de: 'GPX/KML/KMZ-Track-Import; Quellen: Ordner, Galerie, Ganzes Telefon, Google Drive.',
  ),
  VersionHistoryEntry(
    version: '1.0.31',
    tr: 'Kaynaklar sade: Klasör/Galeri/Telefon; her kaynakta «yeniden tara».',
    en: 'Sources simplified: Folder/Gallery/Phone; sync on each source to rescan.',
    de: 'Quellen vereinfacht: Ordner/Galerie/Telefon; Sync pro Quelle zum erneuten Scannen.',
  ),
  VersionHistoryEntry(
    version: '1.0.30',
    tr: 'Güncelleme döngüsü: uygulama artık cache dışı /r/1.0.30/ yolundan açılır (28↔29 takılması).',
    en: 'Update loop fix: app opens from cache-bust path /r/1.0.30/ (stops 28↔29 bounce).',
    de: 'Update-Schleife: App startet über Cache-freien Pfad /r/1.0.30/.',
  ),
  VersionHistoryEntry(
    version: '1.0.29',
    tr: 'iPhone güncelleme takılması: go.html temiz giriş; Ana Ekran ikonunu silip Safari’den go.html açın.',
    en: 'iPhone update stuck: clean go.html entry; delete Home Screen icon and open go.html in Safari.',
    de: 'iPhone-Update hängt: sauberer go.html-Einstieg; Home-Screen-Icon löschen und go.html in Safari öffnen.',
  ),
  VersionHistoryEntry(
    version: '1.0.28',
    tr: 'Zorunlu güncelleme iPhone’da gerçekten yeniler: SW/cache temizlenir, eski main.dart.js takılmaz.',
    en: 'Forced update really refreshes on iPhone: clears SW/cache so old main.dart.js cannot stick.',
    de: 'Zwangsupdate aktualisiert auf iPhone wirklich: SW/Cache wird geleert, altes main.dart.js bleibt nicht hängen.',
  ),
  VersionHistoryEntry(
    version: '1.0.27',
    tr: 'Web güncelleme: canlı version.json da kontrol edilir (yalnızca Pages deploy yetmez diye uyarı kaçmasın).',
    en: 'Web updates: also checks live version.json so a Pages-only deploy still prompts.',
    de: 'Web-Updates: prüft auch live version.json, damit Pages-Deploy allein warnt.',
  ),
  VersionHistoryEntry(
    version: '1.0.26',
    tr: 'Ölü blob URL yok: sekmeyi kapatınca kırık ikon yerine «yeniden seçin»; blob indeksine yazılmaz.',
    en: 'No dead blob URLs: after closing the tab you get “reselect”, not a broken icon; blobs stay out of the index.',
    de: 'Keine toten Blob-URLs: nach Tab-Schließung „erneut auswählen“ statt kaputtem Icon; Blobs nicht im Index.',
  ),
  VersionHistoryEntry(
    version: '1.0.25',
    tr: 'Büyük kütüphanede Galeri\'den ekleme artık yavaşlamıyor.',
    en: 'Adding from Gallery no longer slows down as your library grows.',
    de: 'Hinzufügen aus der Galerie wird bei großer Bibliothek nicht mehr langsam.',
  ),
  VersionHistoryEntry(
    version: '1.0.24',
    tr: '«Yeniden dene» artık web/iPhone’da da çalışıyor — dosya seçim oturumundan GPS okur.',
    en: '“Retry” now works on web/iPhone too — reads GPS from the in-session file.',
    de: '„Erneut versuchen“ funktioniert jetzt auch im Web/iPhone — liest GPS aus der Sitzungsdatei.',
  ),
  VersionHistoryEntry(
    version: '1.0.23',
    tr: 'Web video: yavaş uygulama içi player yok — doğrudan Safari’de açılır.',
    en: 'Web video: skip slow in-app player — opens in Safari immediately.',
    de: 'Web-Video: kein langsamer In-App-Player — sofort in Safari.',
  ),
  VersionHistoryEntry(
    version: '1.0.22',
    tr: 'Web video seçimi: OK sonrası dosya okunmaz; blob/GPS/önizleme ertelenir.',
    en: 'Web video pick: no file reads after OK; blob/GPS/preview deferred.',
    de: 'Web-Video: nach OK keine Dateilesung; Blob/GPS/Vorschau später.',
  ),
  VersionHistoryEntry(
    version: '1.0.21',
    tr: 'Tek video OK sonrası bekleme yok; «kopyalanmadı» yazısı kaldırıldı.',
    en: 'No wait after OK for a single video; removed “not copied” status text.',
    de: 'Kein Warten nach OK bei einem Video; „nicht kopiert“-Text entfernt.',
  ),
  VersionHistoryEntry(
    version: '1.0.20',
    tr: 'Web: OK sonrası anında ekle; GPS arka planda (bekleme yok).',
    en: 'Web: add instantly after OK; GPS in background (no long wait).',
    de: 'Web: sofort nach OK hinzufügen; GPS im Hintergrund.',
  ),
  VersionHistoryEntry(
    version: '1.0.19',
    tr: 'Dosya kopyası yok: yalnızca indeks; eski Hive medya kopyaları silindi.',
    en: 'No file copies: index only; cleared old Hive media copies.',
    de: 'Keine Dateikopien: nur Index; alte Hive-Medienkopien gelöscht.',
  ),
  VersionHistoryEntry(
    version: '1.0.18',
    tr: 'Web: çoklu seçim donması azaltıldı; HEIC önizleme; GoPro HEVC için Safari’de aç.',
    en: 'Web: faster multi-select; HEIC thumbs; open GoPro HEVC in Safari.',
    de: 'Web: schnellere Mehrfachauswahl; HEIC-Vorschau; GoPro-HEVC in Safari.',
  ),
  VersionHistoryEntry(
    version: '1.0.17',
    tr: 'GPS’siz medya listesi üst çubuğun arkasında kalmıyor; başlık altında açık liste.',
    en: 'No-GPS media list no longer hides behind the top bar; clear list below header.',
    de: 'Medien ohne GPS nicht mehr hinter der Leiste; klare Liste unter dem Header.',
  ),
  VersionHistoryEntry(
    version: '1.0.16',
    tr: 'iPhone: Favori/galeri seçimi Safari’de içeri alınır; Seç→işaretle→Ekle (video oynatmadan).',
    en: 'iPhone: Favorites/gallery selection imports on Safari; Select→tap→Add (no video play).',
    de: 'iPhone: Favoriten/Galerie-Auswahl in Safari; Auswählen→tippen→Hinzufügen.',
  ),
  VersionHistoryEntry(
    version: '1.0.15',
    tr: 'iPhone web: önizleme, foto/video oynatma ve GPS okuma (blob + Hive bayt).',
    en: 'iPhone web: preview, photo/video playback and GPS (blob + Hive bytes).',
    de: 'iPhone-Web: Vorschau, Foto/Video-Wiedergabe und GPS (Blob + Hive).',
  ),
  VersionHistoryEntry(
    version: '1.0.14',
    tr: 'Favoriler (tümü) Android/iOS uygulamasında; web’de çoklu seçim rehberi.',
    en: 'Add all Favorites on Android/iOS app; guided multi-select on web.',
    de: 'Alle Favoriten in der Android/iOS-App; Mehrfachauswahl-Hilfe im Web.',
  ),
  VersionHistoryEntry(
    version: '1.0.13',
    tr: 'Haritada ısı lekesi; tıklanınca dairesel foto pin + tarihe göre medya paneli.',
    en: 'Heat blobs on the map; tap shows circular photo pin + date-grouped media panel.',
    de: 'Heat-Blobs auf der Karte; Tippen zeigt Foto-Pin + nach Datum gruppierte Medien.',
  ),
  VersionHistoryEntry(
    version: '1.0.12',
    tr: 'Ana Ekrana/Desktop’a Ekle için kök apple-touch-icon (eski Flutter ikonu kalkar).',
    en: 'Root apple-touch-icon for Add to Home/Desktop (removes old Flutter icon).',
    de: 'Root-apple-touch-icon für „Zum Home/Desktop“ (altes Flutter-Icon weg).',
  ),
  VersionHistoryEntry(
    version: '1.0.11',
    tr: 'MedyaAtlas marka ikonu (web/iPhone); web’de güncelleme kontrolü + sayfa yenileme.',
    en: 'MedyaAtlas brand icons for web/iPhone; web update check + page reload.',
    de: 'MedyaAtlas-Markensymbol für Web/iPhone; Web-Updateprüfung + Seitenreload.',
  ),
  VersionHistoryEntry(
    version: '1.0.10',
    tr: 'iPhone web önbelleği temizlendi; GitHub Pages’te güncel Flutter sürümü.',
    en: 'Cleared iPhone web cache; GitHub Pages serves the current Flutter build.',
    de: 'iPhone-Web-Cache geleert; GitHub Pages liefert den aktuellen Flutter-Build.',
  ),
  VersionHistoryEntry(
    version: '1.0.9',
    tr: 'İptal alt tarama çubuğunda; büyük diskte DCIM/GoPro/DJI önce ve GPS okuma; iPhone için web (dosya seçici).',
    en: 'Cancel on bottom scan bar; prioritize DCIM/GoPro/DJI + GPS on large disks; web for iPhone file pick.',
    de: 'Abbruch in der unteren Scan-Leiste; DCIM/GoPro/DJI zuerst + GPS; Web für iPhone-Dateiauswahl.',
  ),
  VersionHistoryEntry(
    version: '1.0.8',
    tr: 'SD kart Android/data izin hatası atlanır; tarama DCIM ve diğer klasörlerde devam eder.',
    en: 'Skip SD Android/data permission errors; scan continues in DCIM and other folders.',
    de: 'SD Android/data-Berechtigungsfehler überspringen; Scan in DCIM u. a. weiter.',
  ),
  VersionHistoryEntry(
    version: '1.0.7',
    tr: 'SD / harici disk taraması hızlandı; UI kilitlenmesi azaltıldı. GPS derin tarama “yeniden dene” ile.',
    en: 'Faster SD/external disk scanning; less UI freeze. Deep GPS via retry missing.',
    de: 'Schnellerer SD-/Externspeicher-Scan; weniger UI-Einfrieren. Tiefes GPS über erneutes Prüfen.',
  ),
  VersionHistoryEntry(
    version: '1.0.6',
    tr: '2 sürüm geride kalan cihazlarda zorunlu güncelleme; aksi halde uygulama kullanılamaz.',
    en: 'Force update when two or more versions behind; otherwise the app cannot be used.',
    de: 'Zwangsupdate bei zwei oder mehr Versionen Rückstand; sonst ist die App nicht nutzbar.',
  ),
  VersionHistoryEntry(
    version: '1.0.5',
    tr: 'Release derlemesi düzeltildi (video_thumbnail kaldırıldı); güncelleme 1.0.x’e çıkar. Küçük hata düzeltmeleri.',
    en: 'Fixed release build (removed video_thumbnail); updates reach 1.0.x. Minor bug fixes.',
    de: 'Release-Build behoben (video_thumbnail entfernt); Updates erreichen 1.0.x. Kleine Fehlerkorrekturen.',
  ),
  VersionHistoryEntry(
    version: '1.0.4',
    tr: 'Videolar telefonda düğmesiz otomatik oynar; gerekirse telefon oynatıcısı açılır. Küçük hata düzeltmeleri.',
    en: 'Videos auto-play on phone without a play button; falls back to the phone player if needed. Minor bug fixes.',
    de: 'Videos starten auf dem Telefon automatisch ohne Play-Button; sonst Telefon-Player. Kleine Fehlerkorrekturen.',
  ),
  VersionHistoryEntry(
    version: '1.0.3',
    tr: 'Telefonda GoPro/DJI için “Telefonda oynat”; Windows ifadesi kaldırıldı. Küçük hata düzeltmeleri.',
    en: 'Phone playback label for GoPro/DJI on Android; removed Windows wording. Minor bug fixes.',
    de: 'Wiedergabe auf dem Telefon für GoPro/DJI unter Android; Windows-Text entfernt. Kleine Fehlerkorrekturen.',
  ),
  VersionHistoryEntry(
    version: '1.0.2',
    tr:
        'SD kart / harici disk tarama; disk çıkınca pinler gizlenir, takılınca geri gelir. Küçük hata düzeltmeleri.',
    en:
        'Scan SD card / external disk; pins hide when removed and return on remount. Minor bug fixes.',
    de:
        'SD-Karte / externe Festplatte scannen; Pins ausblenden beim Entfernen, zurück beim erneuten Anschließen. Kleine Fehlerkorrekturen.',
  ),
  VersionHistoryEntry(
    version: '1.0.1',
    tr:
        'GoPro GPMF ve DJI SRT/konum okuma; Android’de GoPro/DJI video oynatma. Küçük hata düzeltmeleri.',
    en:
        'GoPro GPMF and DJI SRT/location reading; GoPro/DJI playback on Android. Minor bug fixes.',
    de:
        'GoPro-GPMF- und DJI-SRT/Standortlesung; GoPro/DJI-Wiedergabe auf Android. Kleine Fehlerkorrekturen.',
  ),
  VersionHistoryEntry(
    version: '1.0.0',
    tr:
        'Video ızgarasında ilk kare önizleme; ayarlarda sürüm geçmişi; geliştiren adı sabit kredi. Küçük hata düzeltmeleri.',
    en:
        'First-frame video thumbnails in the grid; version history in settings; fixed developer credit. Minor bug fixes.',
    de:
        'Erste-Frame-Vorschaubilder für Videos; Versionsverlauf in den Einstellungen; fester Entwicklername. Kleine Fehlerkorrekturen.',
  ),
  VersionHistoryEntry(
    version: '0.8.0',
    tr:
        'Marka odaklı arayüz; Türkçe / İngilizce / Almanca; yardım; harita türleri; ayarlar.',
    en:
        'Brand-focused UI; Turkish / English / German; help; map layers; settings.',
    de:
        'Markenorientierte Oberfläche; Türkisch / Englisch / Deutsch; Hilfe; Kartenebenen; Einstellungen.',
  ),
  VersionHistoryEntry(
    version: '0.7.9',
    tr: 'Harita odaklı ana ekran; açılışta otomatik güncelleme kontrolü.',
    en: 'Map-first home screen; automatic update check on launch.',
    de: 'Kartenorientierter Startbildschirm; automatische Update-Prüfung beim Start.',
  ),
  VersionHistoryEntry(
    version: '0.7.8',
    tr: 'Sabit APK imzası — güncelleme için uygulamayı silmeye gerek yok.',
    en: 'Stable APK signing — updates without uninstalling.',
    de: 'Stabile APK-Signatur — Updates ohne Neuinstallation.',
  ),
  VersionHistoryEntry(
    version: '0.7.6',
    tr: 'Tüm telefon medya taraması; GPS konum okuma iyileştirmeleri.',
    en: 'Full-phone media scan; GPS location reading improvements.',
    de: 'Vollständiger Telefon-Medienscan; verbesserte GPS-Standortlesung.',
  ),
  VersionHistoryEntry(
    version: '0.7.3',
    tr: 'Uygulama içi GitHub Releases güncellemesi (Android + Windows).',
    en: 'In-app updates from GitHub Releases (Android + Windows).',
    de: 'In-App-Updates über GitHub Releases (Android + Windows).',
  ),
  VersionHistoryEntry(
    version: '0.7.1',
    tr: 'Windows zip sürümü ve indirme bağlantıları.',
    en: 'Windows zip release and download links.',
    de: 'Windows-Zip-Release und Download-Links.',
  ),
];
