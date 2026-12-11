# frozen_string_literal: true

require_relative "../cihaz"
require_relative "../olcum"

module Stratejiler
  # Önce-A: Kilitli (çevrimiçi zorunlu)
  # Bağlantı yokken tüm düzenlemeleri reddeder. Tutarlılık korunur ama çevrimdışı çalışma %0'a düşer.
  class Kilitli
    AD = "Önce-A: Kilitli (Çevrimiçi Zorunlu)"

    def calistir(senaryo)
      telefon = Cihaz.new(ad: :telefon, not_belgesi: senaryo.baslangic_notu)
      bilgisayar = Cihaz.new(ad: :bilgisayar, not_belgesi: senaryo.baslangic_notu)

      telefon.cevrimdisina_gec(base_sakla: false)
      bilgisayar.cevrimdisina_gec(base_sakla: false)

      senaryo.telefon_duzenlemeleri.each { telefon.duzenle(it, cevrimdisi_izin: false) }
      senaryo.bilgisayar_duzenlemeleri.each { bilgisayar.duzenle(it, cevrimdisi_izin: false) }

      telefon.cevrimici_ol
      bilgisayar.cevrimici_ol

      toplam_talep = telefon.toplam_duzenleme_talebi + bilgisayar.toplam_duzenleme_talebi
      kabul_edilen = telefon.kabul_edilenler.size + bilgisayar.kabul_edilenler.size
      kabul_orani = toplam_talep.zero? ? 0.0 : (kabul_edilen.to_f / toplam_talep * 100.0).round(1)
      tutarsiz = telefon.not_belgesi.ayni_icerik?(bilgisayar.not_belgesi) ? 0.0 : 100.0

      Olcum::KosuSonucu.new(
        strateji: AD,
        tohum: senaryo.tohum,
        kabul_orani: kabul_orani,
        kaybolan_duzenleme: 0,
        tutarsiz_not_orani: tutarsiz,
        gercek_cakisma: 0,
        kullaniciya_dusen: 0,
        jev_cagri_sayisi: 0,
        karar_sureleri_ms: [].freeze
      )
    end
  end
end
