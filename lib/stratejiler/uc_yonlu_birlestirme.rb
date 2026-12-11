# frozen_string_literal: true

require_relative "../cihaz"
require_relative "../karar"
require_relative "../not_belgesi"
require_relative "../olcum"

module Stratejiler
  # Sonra: TRIZ #10 Ön eylem (base saklama) + #1 Bölümleme (blok bazlı 3 yönlü birleştirme)
  #        + Koşulda ayırma (Jev yalnızca gerçek çakışmada çağrılır, eşik altında insana düşer)
  #        + #11 Önceden önlem (Hiçbiri veya hata anında iki sürüm de çakışma kopyası olarak korunur)
  class UcYonluBirlestirme
    AD = "Sonra: TRIZ (#10+#1+Koşul) + Jev"

    Cakisma = Data.define(:blok_id, :base_metin, :telefon_metin, :bilgisayar_metin)
    BirlestirmeRaporu = Data.define(
      :son_not,
      :otomatik_cozulen,
      :cakismalar,
      :karar_kayitlari,
      :kullaniciya_dusen,
      :jev_cagri_sayisi,
      :karar_sureleri_ms
    )

    def initialize(model:, soru:, secenekler:, guven_esigi: Karar::VARSAYILAN_GUVEN_ESIGI, kullanici_cozucu: nil)
      @model = model
      @soru = soru
      @secenekler = secenekler
      @guven_esigi = guven_esigi
      @kullanici_cozucu = kullanici_cozucu
    end

    def calistir(senaryo)
      telefon = Cihaz.new(ad: :telefon, not_belgesi: senaryo.baslangic_notu)
      bilgisayar = Cihaz.new(ad: :bilgisayar, not_belgesi: senaryo.baslangic_notu)

      # TRIZ #10 Ön eylem: Çevrimdışına geçmeden önce ortak base saklanır.
      telefon.cevrimdisina_gec(base_sakla: true)
      bilgisayar.cevrimdisina_gec(base_sakla: true)

      senaryo.telefon_duzenlemeleri.each { telefon.duzenle(it, cevrimdisi_izin: true) }
      senaryo.bilgisayar_duzenlemeleri.each { bilgisayar.duzenle(it, cevrimdisi_izin: true) }

      telefon.cevrimici_ol
      bilgisayar.cevrimici_ol

      rapor = birlestir(base: telefon.base_not, telefon_not: telefon.not_belgesi, bilgisayar_not: bilgisayar.not_belgesi)

      # Eşitlenen son not her iki cihaza da yazılır.
      telefon.notu_guncelle(rapor.son_not)
      bilgisayar.notu_guncelle(rapor.son_not)

      tum_kabul = telefon.kabul_edilenler + bilgisayar.kabul_edilenler
      kaybolan = tum_kabul.count { !rapor.son_not.duzenleme_korundu_mu?(it) }
      toplam_talep = telefon.toplam_duzenleme_talebi + bilgisayar.toplam_duzenleme_talebi
      kabul_orani = toplam_talep.zero? ? 0.0 : (tum_kabul.size.to_f / toplam_talep * 100.0).round(1)
      tutarsiz = telefon.not_belgesi.ayni_icerik?(bilgisayar.not_belgesi) ? 0.0 : 100.0

      Olcum::KosuSonucu.new(
        strateji: AD,
        tohum: senaryo.tohum,
        kabul_orani: kabul_orani,
        kaybolan_duzenleme: kaybolan,
        tutarsiz_not_orani: tutarsiz,
        gercek_cakisma: rapor.cakismalar.size,
        kullaniciya_dusen: rapor.kullaniciya_dusen,
        jev_cagri_sayisi: rapor.jev_cagri_sayisi,
        karar_sureleri_ms: rapor.karar_sureleri_ms.freeze
      )
    end

    # 3 yönlü blok birleştirme: yalnız gerçek çakışmaları tespit eder ve Jev'e gönderir.
    def birlestir(base:, telefon_not:, bilgisayar_not:)
      tum_idler = (base.blok_idleri + telefon_not.blok_idleri + bilgisayar_not.blok_idleri).uniq

      son_bloklar = []
      kopyalar = []
      gecmis = []
      otomatik_cozulen = []
      cakismalar = []
      karar_kayitlari = []
      sureler_ms = []
      kullaniciya_dusen = 0
      jev_cagri_sayisi = 0

      tum_idler.each do |blok_id|
        b_blok = base.blok_bul(blok_id)
        t_blok = telefon_not.blok_bul(blok_id)
        p_blok = bilgisayar_not.blok_bul(blok_id)

        t_degisti = blok_farkli_mi?(b_blok, t_blok)
        p_degisti = blok_farkli_mi?(b_blok, p_blok)

        if !t_degisti && !p_degisti
          son_bloklar << b_blok if b_blok
        elsif t_degisti && !p_degisti
          son_bloklar << t_blok if t_blok
          otomatik_cozulen << { blok_id: blok_id, kaynak: :telefon }
        elsif !t_degisti && p_degisti
          son_bloklar << p_blok if p_blok
          otomatik_cozulen << { blok_id: blok_id, kaynak: :bilgisayar }
        elsif !blok_farkli_mi?(t_blok, p_blok)
          son_bloklar << t_blok if t_blok
          otomatik_cozulen << { blok_id: blok_id, kaynak: :ortak }
        else
          # Gerçek çakışma: iki cihaz aynı bloğu base'ten sonra farklı değiştirdi.
          cakisma = Cakisma.new(
            blok_id: blok_id,
            base_metin: blok_metni(b_blok),
            telefon_metin: blok_metni(t_blok),
            bilgisayar_metin: blok_metni(p_blok)
          )
          cakismalar << cakisma
          jev_cagri_sayisi += 1

          cozum = cakismayi_coz(cakisma, t_blok, p_blok)
          sureler_ms << cozum.fetch(:ms)
          kullaniciya_dusen += 1 if cozum.fetch(:kullaniciya_dustu)
          son_bloklar << cozum.fetch(:blok) if cozum.fetch(:blok)
          kopyalar.concat(cozum.fetch(:kopyalar))
          gecmis.concat(cozum.fetch(:gecmis))
          karar_kayitlari << cozum.fetch(:kayit)
        end
      end

      son_not = NotBelgesi::Not.new(
        baslik: base.baslik,
        bloklar: son_bloklar,
        cakisma_kopyalari: kopyalar,
        gecmis: gecmis
      )

      BirlestirmeRaporu.new(
        son_not: son_not,
        otomatik_cozulen: otomatik_cozulen.freeze,
        cakismalar: cakismalar.freeze,
        karar_kayitlari: karar_kayitlari.freeze,
        kullaniciya_dusen: kullaniciya_dusen,
        jev_cagri_sayisi: jev_cagri_sayisi,
        karar_sureleri_ms: sureler_ms.freeze
      )
    end

    def cakisma_baglami(cakisma)
      <<~BAGLAM.chomp
        Blok: #{cakisma.blok_id}
        Ortak taban (base): #{cakisma.base_metin}
        Telefon (benimki): #{cakisma.telefon_metin}
        Bilgisayar (sunucununki): #{cakisma.bilgisayar_metin}
      BAGLAM
    end

    private

    def cakismayi_coz(cakisma, t_blok, p_blok)
      baglam = cakisma_baglami(cakisma)
      begin
        ham_yanit, ms = Olcum.olc { @model.sec(@soru, @secenekler, baglam: baglam) }
        durum, dagilim = Karar.ayristir(ham_yanit, guven_esigi: @guven_esigi)
      rescue JevHatasi => e
        # TRIZ #11 Önceden önlem: Ağ veya model hatasında bile iki sürüm korunur.
        kopyalar = cift_kopya_olustur(cakisma, "Model hatası: #{e.message}")
        return {
          blok: p_blok || t_blok,
          kopyalar: kopyalar,
          gecmis: [],
          kullaniciya_dustu: true,
          ms: ms || 0,
          kayit: { blok_id: cakisma.blok_id, durum: :hata, secim: :kopya_korundu, dagilim: nil, ms: ms || 0, mesaj: e.message }
        }
      end

      case durum
      when :hicbiri
        # Model "Hiçbiri" dediğinde cevap uydurulmaz; iki sürüm de çakışma kopyası olarak saklanır.
        kopyalar = cift_kopya_olustur(cakisma, "Model Hiçbiri dedi; cevap uydurulmadı")
        {
          blok: p_blok || t_blok,
          kopyalar: kopyalar,
          gecmis: [],
          kullaniciya_dustu: true,
          ms: ms,
          kayit: { blok_id: cakisma.blok_id, durum: :hicbiri, secim: :hicbiri, dagilim: dagilim, ms: ms }
        }
      when :esik_alti
        # TRIZ Koşulda ayırma: Güven eşiğin altındaysa otomatik karar yerine kullanıcıya düşer.
        karar_uygula_veya_sor(cakisma, t_blok, p_blok, :kullaniciya_sor, durum, dagilim, ms)
      when :tamam
        en_iyi_id, = dagilim.max_by(&:last)
        karar_uygula_veya_sor(cakisma, t_blok, p_blok, en_iyi_id, durum, dagilim, ms)
      end
    end

    def karar_uygula_veya_sor(cakisma, t_blok, p_blok, secilen_id, durum, dagilim, ms)
      if secilen_id == :kullaniciya_sor
        if @kullanici_cozucu
          insan_secimi = @kullanici_cozucu.call(cakisma, dagilim, ms)
          return secimi_uygula(cakisma, t_blok, p_blok, insan_secimi, durum, dagilim, ms, kullaniciya_dustu: true)
        end

        kopyalar = cift_kopya_olustur(cakisma, "Kullanıcı onayına bırakıldı (#{durum})")
        return {
          blok: p_blok || t_blok,
          kopyalar: kopyalar,
          gecmis: [],
          kullaniciya_dustu: true,
          ms: ms,
          kayit: { blok_id: cakisma.blok_id, durum: durum, secim: :kullaniciya_sor, dagilim: dagilim, ms: ms }
        }
      end

      secimi_uygula(cakisma, t_blok, p_blok, secilen_id, durum, dagilim, ms, kullaniciya_dustu: false)
    end

    def secimi_uygula(cakisma, t_blok, p_blok, secim_id, durum, dagilim, ms, kullaniciya_dustu:)
      case secim_id
      when :benimki
        gecmis = [NotBelgesi::CakismaKopyasi.new(
          blok_id: cakisma.blok_id,
          cihaz: :bilgisayar,
          metin: cakisma.bilgisayar_metin,
          neden: "Benimki seçildi; sunucu sürümü geçmişe alındı"
        )]
        {
          blok: t_blok,
          kopyalar: [],
          gecmis: gecmis,
          kullaniciya_dustu: kullaniciya_dustu,
          ms: ms,
          kayit: { blok_id: cakisma.blok_id, durum: durum, secim: :benimki, dagilim: dagilim, ms: ms }
        }
      when :sunucununki
        gecmis = [NotBelgesi::CakismaKopyasi.new(
          blok_id: cakisma.blok_id,
          cihaz: :telefon,
          metin: cakisma.telefon_metin,
          neden: "Sunucununki seçildi; telefon sürümü geçmişe alındı"
        )]
        {
          blok: p_blok,
          kopyalar: [],
          gecmis: gecmis,
          kullaniciya_dustu: kullaniciya_dustu,
          ms: ms,
          kayit: { blok_id: cakisma.blok_id, durum: durum, secim: :sunucununki, dagilim: dagilim, ms: ms }
        }
      when :birlestir
        birlesik_metin = <<~METIN.chomp
          <<<<<<< telefon
          #{cakisma.telefon_metin}
          =======
          #{cakisma.bilgisayar_metin}
          >>>>>>> bilgisayar
        METIN
        yeni_surum = [t_blok&.surum || 0, p_blok&.surum || 0].max + 1
        birlesik_blok = NotBelgesi::Blok.new(id: cakisma.blok_id, metin: birlesik_metin, surum: yeni_surum, silindi: false)
        {
          blok: birlesik_blok,
          kopyalar: [],
          gecmis: [],
          kullaniciya_dustu: kullaniciya_dustu,
          ms: ms,
          kayit: { blok_id: cakisma.blok_id, durum: durum, secim: :birlestir, dagilim: dagilim, ms: ms }
        }
      else
        kopyalar = cift_kopya_olustur(cakisma, "İki sürüm de çakışma kopyası olarak korundu")
        {
          blok: p_blok || t_blok,
          kopyalar: kopyalar,
          gecmis: [],
          kullaniciya_dustu: true,
          ms: ms,
          kayit: { blok_id: cakisma.blok_id, durum: durum, secim: secim_id, dagilim: dagilim, ms: ms }
        }
      end
    end

    def cift_kopya_olustur(cakisma, neden)
      [
        NotBelgesi::CakismaKopyasi.new(blok_id: cakisma.blok_id, cihaz: :telefon, metin: cakisma.telefon_metin, neden: neden),
        NotBelgesi::CakismaKopyasi.new(blok_id: cakisma.blok_id, cihaz: :bilgisayar, metin: cakisma.bilgisayar_metin, neden: neden)
      ]
    end

    def blok_farkli_mi?(a, b)
      return false if a.nil? && b.nil?
      return true if a.nil? || b.nil?

      a.metin != b.metin || a.silindi? != b.silindi?
    end

    def blok_metni(blok)
      return "(yok)" if blok.nil?
      return "[SİLİNDİ]" if blok.silindi?

      blok.metin
    end
  end
end
