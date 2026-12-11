# frozen_string_literal: true

require "minitest/autorun"
require "cihaz"
require "karar"
require "not_belgesi"
require "stratejiler/kilitli"
require "stratejiler/son_yazan_kazanir"
require "stratejiler/uc_yonlu_birlestirme"
require_relative "sahte_model"

class BirlestirmeTest < Minitest::Test
  def setup
    @senaryo_verisi = NotBelgesi.senaryo_yukle
    @soru, @secenekler = Karar.secenekleri_yukle
    @base = NotBelgesi.baslangic_notu_kur(@senaryo_verisi)
  end

  def test_farkli_bloklar_degisince_cakisma_olmaz_ve_jev_cagrilmaz
    tel_not = @base.guncelle(:ozet, "Telefon özeti güncelledi.")
    pc_not = @base.guncelle(:mimari, "Bilgisayar mimariyi güncelledi.")

    model = SahteModel.new(hata: { mesaj: "Çağrılmamalıydı" })
    birlestirici = Stratejiler::UcYonluBirlestirme.new(model: model, soru: @soru, secenekler: @secenekler)
    rapor = birlestirici.birlestir(base: @base, telefon_not: tel_not, bilgisayar_not: pc_not)

    assert_equal 0, rapor.cakismalar.size
    assert_equal 0, model.cagri_sayisi
    assert_equal "Telefon özeti güncelledi.", rapor.son_not.blok_bul(:ozet).metin
    assert_equal "Bilgisayar mimariyi güncelledi.", rapor.son_not.blok_bul(:mimari).metin
  end

  def test_ayni_blok_farkli_degisince_gercek_cakisma_tespit_edilir_ve_birlestirilir
    tel_not = @base.guncelle(:ozet, "Telefon yeni özet")
    pc_not = @base.guncelle(:ozet, "Bilgisayar yeni özet")

    model = SahteModel.new(
      secenekler: [
        { id: :benimki, etiket: "Benimki", olasilik: 0.10 },
        { id: :sunucununki, etiket: "Sunucununki", olasilik: 0.10 },
        { id: :birlestir, etiket: "Birleştir", olasilik: 0.72 },
        { id: :kullaniciya_sor, etiket: "Kullanıcıya sor", olasilik: 0.05 },
        { id: :hicbiri, etiket: "Hiçbiri", olasilik: 0.03 }
      ]
    )

    birlestirici = Stratejiler::UcYonluBirlestirme.new(model: model, soru: @soru, secenekler: @secenekler)
    rapor = birlestirici.birlestir(base: @base, telefon_not: tel_not, bilgisayar_not: pc_not)

    assert_equal 1, rapor.cakismalar.size
    assert_equal 1, model.cagri_sayisi
    birlesik = rapor.son_not.blok_bul(:ozet).metin
    assert_includes birlesik, "<<< telefon\nTelefon yeni özet"
    assert_includes birlesik, ">>> bilgisayar\nBilgisayar yeni özet"
  end

  def test_hicbiri_gelince_cevap_uydurulmaz_iki_surum_de_korunur
    tel_not = @base.guncelle(:guvenlik, "Telefon güvenlik kuralı")
    pc_not = @base.guncelle(:guvenlik, "Bilgisayar güvenlik kuralı")

    model = SahteModel.new(
      secenekler: [
        { id: :benimki, etiket: "Benimki", olasilik: 0.10 },
        { id: :sunucununki, etiket: "Sunucununki", olasilik: 0.10 },
        { id: :birlestir, etiket: "Birleştir", olasilik: 0.10 },
        { id: :kullaniciya_sor, etiket: "Kullanıcıya sor", olasilik: 0.05 },
        { id: :hicbiri, etiket: "Hiçbiri", olasilik: 0.65 }
      ]
    )

    birlestirici = Stratejiler::UcYonluBirlestirme.new(model: model, soru: @soru, secenekler: @secenekler)
    rapor = birlestirici.birlestir(base: @base, telefon_not: tel_not, bilgisayar_not: pc_not)

    assert_equal 1, rapor.kullaniciya_dusen
    assert_equal 2, rapor.son_not.cakisma_kopyalari.size
    assert_equal :hicbiri, rapor.karar_kayitlari.first.fetch(:durum)
    kopya_metinleri = rapor.son_not.cakisma_kopyalari.map(&:metin)
    assert_includes kopya_metinleri, "Telefon güvenlik kuralı"
    assert_includes kopya_metinleri, "Bilgisayar güvenlik kuralı"
  end

  def test_esik_alti_karar_kullaniciya_duser_ve_veri_kaybolmaz
    tel_not = @base.guncelle(:teslim, "Telefon teslim notu")
    pc_not = @base.guncelle(:teslim, "Bilgisayar teslim notu")

    model = SahteModel.new(
      secenekler: [
        { id: :benimki, etiket: "Benimki", olasilik: 0.35 },
        { id: :sunucununki, etiket: "Sunucununki", olasilik: 0.35 },
        { id: :birlestir, etiket: "Birleştir", olasilik: 0.20 },
        { id: :kullaniciya_sor, etiket: "Kullanıcıya sor", olasilik: 0.05 },
        { id: :hicbiri, etiket: "Hiçbiri", olasilik: 0.05 }
      ]
    )

    birlestirici = Stratejiler::UcYonluBirlestirme.new(model: model, soru: @soru, secenekler: @secenekler, guven_esigi: 0.60)
    rapor = birlestirici.birlestir(base: @base, telefon_not: tel_not, bilgisayar_not: pc_not)

    assert_equal 1, rapor.kullaniciya_dusen
    assert_equal :esik_alti, rapor.karar_kayitlari.first.fetch(:durum)
    assert_equal 2, rapor.son_not.cakisma_kopyalari.size
  end

  def test_ag_hatasinda_onceden_onlem_ile_iki_surum_korunur
    tel_not = @base.guncelle(:ozet, "Telefon özeti")
    pc_not = @base.guncelle(:ozet, "Bilgisayar özeti")

    model = SahteModel.new(AgHatasi.new("Bağlantı yok"))
    birlestirici = Stratejiler::UcYonluBirlestirme.new(model: model, soru: @soru, secenekler: @secenekler)
    rapor = birlestirici.birlestir(base: @base, telefon_not: tel_not, bilgisayar_not: pc_not)

    assert_equal 1, rapor.kullaniciya_dusen
    assert_equal :hata, rapor.karar_kayitlari.first.fetch(:durum)
    assert_equal 2, rapor.son_not.cakisma_kopyalari.size
  end

  def test_uc_strateji_celiskiyi_ve_cozumu_dogru_olcer
    senaryo = SenaryoUretici.uret(senaryo_verisi: @senaryo_verisi, tohum: 1)

    kilitli_sonuc = Stratejiler::Kilitli.new.calistir(senaryo)
    assert_equal 0.0, kilitli_sonuc.kabul_orani
    assert_equal 0, kilitli_sonuc.kaybolan_duzenleme

    lww_sonuc = Stratejiler::SonYazanKazanir.new.calistir(senaryo)
    assert_equal 100.0, lww_sonuc.kabul_orani
    assert_operator lww_sonuc.kaybolan_duzenleme, :>, 0
    # LWW notları eşitler (tutarsızlık yok) ama düzenlemeleri kaybeder
    assert_equal 0.0, lww_sonuc.tutarsiz_not_orani

    model = SahteModel.new(
      secenekler: [
        { id: :benimki, etiket: "Benimki", olasilik: 0.10 },
        { id: :sunucununki, etiket: "Sunucununki", olasilik: 0.10 },
        { id: :birlestir, etiket: "Birleştir", olasilik: 0.72 },
        { id: :kullaniciya_sor, etiket: "Kullanıcıya sor", olasilik: 0.05 },
        { id: :hicbiri, etiket: "Hiçbiri", olasilik: 0.03 }
      ]
    )
    triz_sonuc = Stratejiler::UcYonluBirlestirme.new(
      model: model, soru: @soru, secenekler: @secenekler
    ).calistir(senaryo)

    assert_equal 100.0, triz_sonuc.kabul_orani
    assert_equal 0, triz_sonuc.kaybolan_duzenleme
    assert_equal 0.0, triz_sonuc.tutarsiz_not_orani
    assert_equal 2, triz_sonuc.jev_cagri_sayisi
  end
end
