# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require "cli"
require "karar"
require "karne"
require_relative "sahte_model"

class KarneTest < Minitest::Test
  def setup
    @soru, @secenekler = Karar.secenekleri_yukle
  end

  def test_ceza_kurali_araliklara_gore_hesaplanir
    sonuclar = [0, 0.05, 0.30, 0.65].map { Karne.ceza(it) }
    assert_equal [0, 1, 2, 5], sonuclar
  end

  def test_karne_toplam_ceza_rozet_ve_uclar
    karne = Karne.new
    dagilim = { birlestir: 0.75, benimki: 0.15, sunucununki: 0.05, kullaniciya_sor: 0.03, hicbiri: 0.02 }

    karne.ekle(blok_id: :ozet, durum: :tamam, kullanici_secimi: :birlestir, dagilim: dagilim, ms: 120)
    karne.ekle(blok_id: :mimari, durum: :tamam, kullanici_secimi: :benimki, dagilim: dagilim, ms: 240)

    assert_equal 5, karne.toplam_ceza
    assert_equal({ 0 => 1, 5 => 1 }, karne.ceza_dagilimi)
    assert_equal [[:ozet, 120], [:mimari, 240]], karne.en_hizli_ve_en_yavas
    assert_equal ["Sıfır Kayıp", "Asi Editör"], karne.rozetler(kaybolan_duzenleme: 0)
  end

  def test_gecersiz_kullanici_girdisi_tekrar_sorulur
    cikti = StringIO.new
    girdi = StringIO.new("08\nabc\n-1\n2\n")
    secilen = CLI.sec(%w[Benimki Sunucununki], girdi: girdi, cikti: cikti)

    assert_equal "Sunucununki", secilen
    assert_equal 3, cikti.string.scan("arası bir sayı").size
  end

  def test_demo_akisi_sahte_model_ve_stringio_ile_ucdan_uca_calisir
    model = SahteModel.new(
      [
        {
          secenekler: [
            { id: :benimki, etiket: "Benimki", olasilik: 0.10 },
            { id: :sunucununki, etiket: "Sunucununki", olasilik: 0.10 },
            { id: :birlestir, etiket: "Birleştir", olasilik: 0.72 },
            { id: :kullaniciya_sor, etiket: "Kullanıcıya sor", olasilik: 0.05 },
            { id: :hicbiri, etiket: "Hiçbiri", olasilik: 0.03 }
          ]
        },
        {
          secenekler: [
            { id: :benimki, etiket: "Benimki", olasilik: 0.10 },
            { id: :sunucununki, etiket: "Sunucununki", olasilik: 0.10 },
            { id: :birlestir, etiket: "Birleştir", olasilik: 0.10 },
            { id: :kullaniciya_sor, etiket: "Kullanıcıya sor", olasilik: 0.05 },
            { id: :hicbiri, etiket: "Hiçbiri", olasilik: 0.65 }
          ]
        }
      ]
    )

    girdi = StringIO.new("3\n4\n")
    cikti = StringIO.new
    cli = CLI.new(model: model, girdi: girdi, cikti: cikti)
    karne = cli.demo_calistir(tohum: 1)

    assert_equal 2, karne.kayitlar.size
    assert_equal 0, karne.toplam_ceza
    assert_includes cikti.string, "MODEL: HİÇBİRİ"
    assert_includes cikti.string, "ms"
    assert_includes cikti.string, "Jev'in İkizi"
  end
end
