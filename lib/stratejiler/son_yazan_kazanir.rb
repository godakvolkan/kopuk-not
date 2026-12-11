# frozen_string_literal: true

require_relative "../cihaz"
require_relative "../olcum"

module Stratejiler
  # Önce-B: Son Yazan Kazanır (Last-Write-Wins / LWW)
  # Çevrimdışı tüm düzenlemeleri kabul eder, ancak eşitlemede base ve blok ayrımı olmadığı için
  # son eşitleyen cihaz notun tamamını sunucunun üzerine yazar; diğer cihazın düzenlemeleri kaybolur.
  class SonYazanKazanir
    AD = "Önce-B: Son Yazan Kazanır (LWW)"

    def calistir(senaryo)
      telefon = Cihaz.new(ad: :telefon, not_belgesi: senaryo.baslangic_notu)
      bilgisayar = Cihaz.new(ad: :bilgisayar, not_belgesi: senaryo.baslangic_notu)

      telefon.cevrimdisina_gec(base_sakla: false)
      bilgisayar.cevrimdisina_gec(base_sakla: false)

      senaryo.telefon_duzenlemeleri.each { telefon.duzenle(it, cevrimdisi_izin: true) }
      senaryo.bilgisayar_duzenlemeleri.each { bilgisayar.duzenle(it, cevrimdisi_izin: true) }

      # Bilgisayar önce sunucuya yazar, ardından telefon notun tamamını üzerine yazar.
      telefon.cevrimici_ol
      bilgisayar.cevrimici_ol
      sunucu_notu = bilgisayar.not_belgesi
      sunucu_notu = telefon.not_belgesi

      # Eşitlemenin sonunda iki cihaz da sunucudaki son notu çeker: notlar aynı olur,
      # ama bilgisayarın üzerine yazılan düzenlemeleri artık hiçbir yerde yoktur.
      telefon.notu_guncelle(sunucu_notu)
      bilgisayar.notu_guncelle(sunucu_notu)

      tum_kabul = telefon.kabul_edilenler + bilgisayar.kabul_edilenler
      kaybolan = tum_kabul.count { !sunucu_notu.duzenleme_korundu_mu?(it) }
      toplam_talep = telefon.toplam_duzenleme_talebi + bilgisayar.toplam_duzenleme_talebi
      kabul_orani = toplam_talep.zero? ? 0.0 : (tum_kabul.size.to_f / toplam_talep * 100.0).round(1)
      tutarsiz = telefon.not_belgesi.ayni_icerik?(bilgisayar.not_belgesi) ? 0.0 : 100.0

      Olcum::KosuSonucu.new(
        strateji: AD,
        tohum: senaryo.tohum,
        kabul_orani: kabul_orani,
        kaybolan_duzenleme: kaybolan,
        tutarsiz_not_orani: tutarsiz,
        gercek_cakisma: 0,
        kullaniciya_dusen: 0,
        jev_cagri_sayisi: 0,
        karar_sureleri_ms: [].freeze
      )
    end
  end
end
