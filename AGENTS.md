# Proje Kuralları (AGENTS.md)

Bu depo (`kopuk-not`), **YZM379 — Vaka #22: Çevrimdışı Not Uygulaması (Çakışma Simülatörü)** ödevi için Ruby 3.4 standart kütüphanesiyle geliştirilmiş CLI aracını içerir.

## Çalıştırma ve Test Komutları

- **Canlı etkileşimli demo (karne + ms):**
  ```bash
  ruby uygulama.rb
  ```
- **Öncesi / sonrası 5 koşuluk ölçüm tablosu:**
  ```bash
  ruby uygulama.rb olc --kosu 5
  ```
- **Güven eşiği duyarlılık ölçümü (`0.50`, `0.60`, `0.75`):**
  ```bash
  ruby uygulama.rb esik --kosu 5
  ```
- **Ağa çıkmayan Minitest test paketi:**
  ```bash
  ruby -Ilib -Itest -e 'Dir["test/*_test.rb"].sort.each { require File.expand_path(it) }'
  ```

## Ruby Kuralları (YZM379 Cookbook)

- **Yalnızca standart kütüphane:** Harici gem eklenmez (`net/http`, `uri`, `json`, `yaml`, `openssl`, `minitest`, `stringio`).
- **Kullanıcı girdisi:** `Integer(s, 10, exception: false)`; `to_i` YASAK (sessiz 0 üretir).
- **İlk eşleşme ve dönüştürme:** İlk eşleşme için `detect` (`select.first` YASAK); seç + dönüştür için `filter_map`.
- **Sıralama ve toplama:** `sort_by`, `max_by`, `minmax_by`, `sum`, `tally` kullanılır; bloklu `sort` yalnızca çok anahtarlı karşılaştırmada kullanılır.
- **Değer nesnesi:** `Data.define` kullanılır; `OpenStruct` YASAK.
- **YAML / JSON okuma:** `YAML.safe_load_file(..., symbolize_names: true)` ve `JSON.parse(..., symbolize_names: true)`; `YAML.load` YASAK. Kod içinde her yerde `Symbol` anahtar kullanılır.
- **Süre ölçümü:** `Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)`; `Time.now` farkı YASAK.
- **Gizli anahtar:** `ENV.fetch` + `abort`; `ENV[...]` ile sessiz `nil` YASAK. API anahtarları (`JEV_API_KEY`, `COHERE_API_KEY`, `GEMINI_API_KEY`) asla koda, teste, README'ye veya git geçmişine yazılmaz.
- **İstisna yönetimi:** İstisna akış kontrolü için kullanılmaz; ağ hatasında `retry` + kök nedeni `.cause` ile koruyan anlamlı `raise` (`AgHatasi`). HTTP 429 yanıtında `Retry-After` başlığına uyulur.
- **Bağımlılık enjeksiyonu:** Ağa çıkan veya G/Ç yapan her sınıf (`JevIstemcisi`, `CLI`, `Stratejiler::UcYonluBirlestirme`) bağımlılıklarını `initialize` üzerinden alır; tüm testler sahte model (`SahteModel`) ve `StringIO` ile ağa çıkmadan çalışır.
- **Fail-closed ve "Hiçbiri" kuralı:** Beklenmeyen yanıt biçiminde program sessizce geçmez (`NoMatchingPatternError` / `JevHatasi`). Olasılıklar asla `rand` veya sabit sayıyla üretilmez. Model `"Hiçbiri"` dediğinde cevap uydurulmaz; iki sürüm de çakışma kopyası olarak korunur.
- **Yasaklar:** Monkey patch ve `method_missing` kesinlikle yasaktır.
- **Kodlama:** Tüm Ruby dosyalarında `# frozen_string_literal: true` bulunur; metot ve değişken adları saf ASCII karakterlerle yazılır.
