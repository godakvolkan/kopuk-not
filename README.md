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

## Öncesi / Sonrası Ölçüm Tablosu (5 koşu, tohum: `1..5`)

| Ölçüm (5 koşu ort., min–maks) | Önce-A: Kilitli (Çevrimiçi Zorunlu) | Önce-B: Son Yazan Kazanır (LWW) | Sonra: TRIZ (#10+#1+Koşul) + Jev |
|---|---:|---:|---:|
| ↑ Çevrimdışı kabul edilen düzenleme (%) | %0.0 | %100.0 | *Canlı API ölçümü bekleniyor* |
| ↓ Kaybolan düzenleme (adet) | 0.00 (0–0) | 6.00 (6–6) | *Canlı API ölçümü bekleniyor* |
| ↓ Tutarsız not (%) | %0.0 | %100.0 | *Canlı API ölçümü bekleniyor* |
| Kullanıcıya düşen çakışma (adet) | 0.00 | 0.00 | *Canlı API ölçümü bekleniyor* |
| Jev çağrısı (adet) | 0.00 | 0.00 | *Canlı API ölçümü bekleniyor* |
| Karar süresi (ms) | — | — | *Canlı API ölçümü bekleniyor* |

> **Not:** Önce-A ve Önce-B satırları `data/senaryo.yml` üzerinden 5 tohumla (`1..5`) ölçülen gerçek değerlerdir. **Sonra** sütunu, canlı karar modeli anahtarı (`JEV_API_KEY`, `COHERE_API_KEY` veya `GEMINI_API_KEY`) tanımlanıp `ruby uygulama.rb olc --kosu 5` çalıştırıldıktan sonra gerçek ölçüm çıktısıyla güncellenecektir; sabit sayı veya `rand` kullanılmaz.

## Çalıştırma Komutu

API anahtarını yalnızca kendi kabuğunuzda tanımlayın (koda veya git geçmişine yazmayın):

```powershell
# PowerShell (JEV_API_KEY, COHERE_API_KEY veya GEMINI_API_KEY)
$env:JEV_API_KEY="anahtariniz"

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

## Yapamadıklarım

- Gerçek mobil/masaüstü istemciler ve kalıcı veritabanı yerine iki cihazı (`telefon`, `bilgisayar`) bellek içi simüle eden bir CLI kuruldu.
- Karakter düzeyinde CRDT veya Operational Transformation (OT) uygulanmadı; bunun yerine paragraf bloğu düzeyinde 3 yönlü birleştirme yapıldı.
- `"Birleştir"` seçeneği satır içi akıllı özetleme yapmaz; iki metni Git tarzı çakışma işaretleriyle (`<<<<<<< telefon` / `=======` / `>>>>>>> bilgisayar`) alt alta korur.
- Gerçek cihaz saati kayması (clock skew) modellenmedi; senaryo deterministik tohumlu düzenleme akışıyla üretildi.

---
*Atıf: Jev + TRIZ fikri — YZM379, Dr. Nurettin ŞENYER*
