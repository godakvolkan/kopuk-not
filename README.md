# kopuk-not — Çevrimdışı Not Uygulaması (Çakışma Simülatörü)

YZM379 — Ruby ve Modern Web Mimarisi · Vaka #22 · **Volkan Godak**

## Vaka: Çevrimdışı not uygulaması — iki cihazda düzenlenen not eşitlenince düzenlemeler kayboluyor

```
Kim acı çekiyor?   Notunu telefon + bilgisayardan, internetsiz düzenleyen kullanıcı
↑ İyileşen         Çevrimdışı çalışma: çevrimdışıyken kabul edilen düzenleme (%)
↓ Bozulan          Eşitleme tutarlılığı: kaybolan düzenleme (adet), tutarsız not (%)
TRIZ               #10 Ön eylem + #1 Bölümleme + Koşulda ayırma + #11 Önceden önlem
                   — Çevrimdışına geçmeden ortak sürüm (base) saklanır, not bloklara bölünür ve
                   3 yönlü birleştirme yapılır. Jev yalnızca gerçek çakışmada çağrılır; düşük
                   güvende kullanıcıya düşer; "Hiçbiri" veya ağ hatasında iki sürüm de korunur.
Jev karar noktası  "İki cihaz aynı not bloğunu çevrimdışı düzenledi. Veri kaybını önlemek için
                   hangi sürüm uygulanmalı?"
                   → [Benimki, Sunucununki, Birleştir, Kullanıcıya sor, Hiçbiri]
```

## Öncesi / Sonrası Ölçüm Tablosu (5 koşu, tohum: `1..5`, eşik: `%60`)

| Ölçüm (5 koşu ort., min–maks) | Önce-A: Kilitli (Çevrimiçi Zorunlu) | Önce-B: Son Yazan Kazanır (LWW) | Sonra: TRIZ (#10+#1+Koşul) + Jev |
|---|---:|---:|---:|
| ↑ Çevrimdışı kabul edilen düzenleme (%) | %0.0 | %100.0 | **%100.0** |
| ↓ Kaybolan düzenleme (adet) | 0.00 (0–0) | 6.00 (6–6) | **0.00 (0–0)** |
| ↓ Tutarsız not (%) | %0.0 | %0.0 | **%0.0** |
| Kullanıcıya düşen çakışma (adet) | 0.00 | 0.00 | 2.00 |
| Jev çağrısı (adet) | 0.00 | 0.00 | 2.00 |
| Karar süresi (ms) | — | — | **408.9 (344–487)** |

> **Ölçüm ortamı:** Ruby 3.4.13, karar modeli `Google Gemini Decisions` (`gemini-decision-1`, `GEMINI_API_KEY`), 5 koşu (`tohum: 1..5`), toplam 10 canlı API çağrısı (`CLOCK_MONOTONIC`).
>
> **Eşik duyarlılığı (`ruby uygulama.rb esik --kosu 5`, 30 ek çağrı):** `%50` → `399.5 ms (326–499)`, `%60` → `379.8 ms (310–498)`, `%75` → `375.8 ms (332–513)` (tüm eşiklerde kaybolan düzenleme `0.00`, kullanıcıya düşen `2.00`). Tohum 1 ham olasılıklarında model iki belirsiz çakışmada da en yüksek olasılığı `"Hiçbiri"` seçeneğine verdi (`mimari`: `%65.6 Hiçbiri`, `333 ms`; `guvenlik`: `%32.0 Hiçbiri`, `358 ms`); program cevap uydurmadı ve iki sürümü de çakışma kopyası olarak korudu.

## Çalıştırma Komutu

API anahtarını yalnızca kendi kabuğunuzda tanımlayın (koda veya git geçmişine yazmayın):

```powershell
# PowerShell (JEV_API_KEY, COHERE_API_KEY veya GEMINI_API_KEY)
$env:GEMINI_API_KEY="anahtariniz"

# Canlı demo: etkileşimli çakışma turu + arka plan Thread + karar süresi (ms) + karne
ruby uygulama.rb

# 3 strateji × 5 koşu ölçüm tablosu
ruby uygulama.rb olc --kosu 5

# Güven eşiği duyarlılık ölçümü (0.50 / 0.60 / 0.75)
ruby uygulama.rb esik --kosu 5
```

Ağa çıkmayan Minitest test paketi (sahte model + `StringIO`):

```powershell
ruby -Ilib -Itest -e 'Dir[\"test/*_test.rb\"].sort.each { require File.expand_path(it) }'
```

```bash
# Bash / Zsh
ruby -Ilib -Itest -e 'Dir["test/*_test.rb"].sort.each { require File.expand_path(it) }'
```

## Yapamadıklarım

- Gerçek mobil/masaüstü istemciler ve kalıcı veritabanı yerine iki cihazı (`telefon`, `bilgisayar`) bellek içi simüle eden bir CLI kuruldu.
- Karakter düzeyinde CRDT veya Operational Transformation (OT) uygulanmadı; bunun yerine paragraf bloğu düzeyinde 3 yönlü birleştirme yapıldı.
- `"Birleştir"` seçeneği satır içi akıllı özetleme yapmaz; iki metni alt alta (`<<< telefon` / `>>> bilgisayar`) işaretleriyle korur, kullanıcı sonradan düzenler.
- Gerçek cihaz saati kayması (clock skew) modellenmedi; senaryo deterministik tohumlu düzenleme akışıyla üretildi.
- **Ölçümlerde `"Hiçbiri"` baskın çıktı:** `gemini-decision-1` ile yapılan 5 koşuluk ölçümde model, iki cihazın birbirine denk teknik metin değişikliklerinde `"Hiçbiri"` seçeneğini öne çıkardı; bu yüzden otomatik birleştirme yerine 2/2 çakışma güvenli kopya olarak kullanıcıya bırakıldı. Veri kaybı `0.00` kaldı ancak kullanıcı müdahalesi sıfırlanamadı.
- Senaryo her tohumda tam 2 gerçek çakışma üretiyor; bu yüzden "Önce" sütunlarında 5 koşunun sonucu aynı (`6–6`). Koşular arasındaki fark karar süresinde (ms) görülüyor.

## TRIZ Çözümünün Koddaki Karşılığı

| İlke / Ayırma | Kodda nerede? | Gerekçe |
|---|---|---|
| **#10 Ön eylem** | `Cihaz#cevrimdisina_gec` (`lib/cihaz.rb`) | Çevrimdışına geçmeden ortak `base` sürümü saklanır; hangi cihazın neyi değiştirdiği ancak `base` ile bilinebilir. |
| **#1 Bölümleme** | `NotBelgesi::Blok`, `Stratejiler::UcYonluBirlestirme#birlestir` | Not tek parça yerine paragraf bloklarına bölünür; farklı bloklardaki düzenlemeler çakışma üretmeden otomatik birleştirilir. |
| **Koşulda ayırma** | `UcYonluBirlestirme#birlestir`, `Karar.ayristir` | Jev yalnızca iki cihaz aynı bloğu farklı değiştirdiğinde çağrılır; en yüksek olasılık güven eşiğinin altındaysa otomatik karar yerine kullanıcıya düşer. |
| **#11 Önceden önlem** | `UcYonluBirlestirme#cakismayi_coz` | Model `"Hiçbiri"` dediğinde veya ağ/API hatası oluştuğunda cevap uydurulmaz; iki sürüm de `CakismaKopyasi` olarak korunur. |
| **#24 Aracı** | `JevIstemcisi` (`lib/jev_istemcisi.rb`) | Karar modeli sağlayıcısı (Jev / Cohere / Gemini) ince bir sarmalayıcı arkasına alınır; testte `SahteModel` yerine geçer. |

## Oyunlaştırma (Karne)

- Canlı demoda kullanıcıya gerçek çakışmalar gösterilir; kullanıcı düşünürken Jev çağrısı arka planda `Thread` ile koşar.
- Kullanıcının seçimi ile Jev'in en yüksek olasılıklı tercihi arasındaki farka göre ceza puanı (`0`, `1`, `2`, `5`) hesaplanır.
- Her kararın süresi (`ms`) ve toplam sonuçta rozetler (**Sıfır Kayıp**, **Jev'in İkizi**, **Dengeli Editör**, **Asi Editör**) gösterilir.

---
*Atıf: Jev + TRIZ fikri — YZM379, Dr. Nurettin ŞENYER*
