# frozen_string_literal: true

module Olcum
  # Tarif 7 (yield ile ölçen blok): CLOCK_MONOTONIC ile süreyi milisaniye cinsinden ölçer.
  def self.olc
    t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)
    sonuc = yield
    sure_ms = Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond) - t0
    [sonuc, [sure_ms, 0].max]
  end

  KosuSonucu = Data.define(
    :strateji,
    :tohum,
    :kabul_orani,
    :kaybolan_duzenleme,
    :tutarsiz_not_orani,
    :gercek_cakisma,
    :kullaniciya_dusen,
    :jev_cagri_sayisi,
    :karar_sureleri_ms
  )

  Ozet = Data.define(
    :strateji,
    :kosu_sayisi,
    :kabul_orani_ort,
    :kaybolan_ort,
    :kaybolan_min,
    :kaybolan_maks,
    :tutarsiz_not_ort,
    :cakisma_ort,
    :kullaniciya_dusen_ort,
    :jev_cagri_ort,
    :karar_ms_ort,
    :karar_ms_min,
    :karar_ms_maks
  )

  def self.ozetle(sonuclar)
    strateji = sonuclar.first.strateji
    n = sonuclar.size.to_f
    kaybolanlar = sonuclar.map(&:kaybolan_duzenleme)
    tum_ms = sonuclar.flat_map(&:karar_sureleri_ms)

    Ozet.new(
      strateji: strateji,
      kosu_sayisi: sonuclar.size,
      kabul_orani_ort: (sonuclar.sum(&:kabul_orani) / n).round(1),
      kaybolan_ort: (kaybolanlar.sum / n).round(2),
      kaybolan_min: kaybolanlar.min,
      kaybolan_maks: kaybolanlar.max,
      tutarsiz_not_ort: (sonuclar.sum(&:tutarsiz_not_orani) / n).round(1),
      cakisma_ort: (sonuclar.sum(&:gercek_cakisma) / n).round(2),
      kullaniciya_dusen_ort: (sonuclar.sum(&:kullaniciya_dusen) / n).round(2),
      jev_cagri_ort: (sonuclar.sum(&:jev_cagri_sayisi) / n).round(2),
      karar_ms_ort: tum_ms.empty? ? nil : (tum_ms.sum.to_f / tum_ms.size).round(1),
      karar_ms_min: tum_ms.min,
      karar_ms_maks: tum_ms.max
    )
  end

  def self.tablo_bicimle(ozetler)
    satirlar = [
      "| Strateji | Çevrimdışı Kabul (%) | Kaybolan Düzenleme (ort, min–maks) | Tutarsız Not (%) | Kullanıcıya Düşen | Jev Çağrısı | Karar Süresi (ms) |",
      "|---|---:|---:|---:|---:|---:|---:|"
    ]

    ozetler.each do |ozet|
      ms_metin = if ozet.karar_ms_ort
                   format("%.1f (%d–%d)", ozet.karar_ms_ort, ozet.karar_ms_min, ozet.karar_ms_maks)
                 else
                   "—"
                 end

      satirlar << format(
        "| %s | %%%.1f | %.2f (%d–%d) | %%%.1f | %.2f | %.2f | %s |",
        ozet.strateji,
        ozet.kabul_orani_ort,
        ozet.kaybolan_ort,
        ozet.kaybolan_min,
        ozet.kaybolan_maks,
        ozet.tutarsiz_not_ort,
        ozet.kullaniciya_dusen_ort,
        ozet.jev_cagri_ort,
        ms_metin
      )
    end

    satirlar.join("\n")
  end
end
