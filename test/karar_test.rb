# frozen_string_literal: true

require "minitest/autorun"
require "jev_istemcisi"
require "karar"
require_relative "sahte_model"

class KararTest < Minitest::Test
  def setup
    @soru, @secenekler = Karar.secenekleri_yukle
  end

  def test_normal_dagilim_ayristirilir
    yanit = {
      secenekler: [
        { id: :benimki, etiket: "Benimki", olasilik: 0.15 },
        { id: :sunucununki, etiket: "Sunucununki", olasilik: 0.10 },
        { id: :birlestir, etiket: "Birleştir", olasilik: 0.65 },
        { id: :kullaniciya_sor, etiket: "Kullanıcıya sor", olasilik: 0.08 },
        { id: :hicbiri, etiket: "Hiçbiri", olasilik: 0.02 }
      ]
    }

    durum, dagilim = Karar.ayristir(yanit, guven_esigi: 0.60)
    assert_equal :tamam, durum
    assert_in_delta 0.65, dagilim.fetch(:birlestir), 0.001
  end

  def test_hicbiri_gucluyse_cevap_uydurulmaz
    model = SahteModel.new(
      secenekler: [
        { id: :birlestir, etiket: "Birleştir", olasilik: 0.30 },
        { id: :hicbiri, etiket: "Hiçbiri", olasilik: 0.70 }
      ]
    )

    yanit = model.sec(@soru, @secenekler)
    durum, dagilim = Karar.ayristir(yanit)
    assert_equal :hicbiri, durum
    assert_in_delta 0.70, dagilim.fetch(:hicbiri), 0.001
  end

  def test_esik_alti_olasilik_kullaniciya_duser
    yanit = {
      secenekler: [
        { id: :benimki, etiket: "Benimki", olasilik: 0.40 },
        { id: :sunucununki, etiket: "Sunucununki", olasilik: 0.35 },
        { id: :birlestir, etiket: "Birleştir", olasilik: 0.20 },
        { id: :kullaniciya_sor, etiket: "Kullanıcıya sor", olasilik: 0.03 },
        { id: :hicbiri, etiket: "Hiçbiri", olasilik: 0.02 }
      ]
    }

    durum, _dagilim = Karar.ayristir(yanit, guven_esigi: 0.60)
    assert_equal :esik_alti, durum
  end

  def test_hata_sekli_jev_hatasi_firlatir
    assert_raises(JevHatasi) do
      Karar.ayristir({ hata: { mesaj: "HTTP 500" } })
    end
  end

  def test_beklenmeyen_yanit_sekli_fail_closed_hata_verir
    assert_raises(NoMatchingPatternError) do
      Karar.ayristir({ rastgele: 123 })
    end
  end

  def test_siralama_detect_ve_filter_map
    dagilim = { benimki: 0.15, birlestir: 0.75, hicbiri: 0.10 }
    sira = Karar.siralama(dagilim)
    assert_equal 1, sira.fetch(:birlestir)
    assert_equal 2, sira.fetch(:benimki)

    bulunan = Karar.secenek_bul(@secenekler, :birlestir)
    assert_equal "Birleştir", bulunan.etiket

    gucluler = Karar.guclu_adaylar(
      [
        { etiket: "Birleştir", olasilik: 0.75 },
        { etiket: "Benimki", olasilik: 0.15 },
        { etiket: "Hiçbiri", olasilik: 0.05 }
      ],
      esik: 0.10
    )
    assert_equal %w[Birleştir Benimki], gucluler
  end

  def test_jev_istemcisi_gecerli_yaniti_donusturur
    istekci = lambda do |_uri, basliklar, _govde, _zaman_asimi|
      assert_equal "Bearer gizli", basliklar.fetch("Authorization")
      {
        code: 200,
        body: JSON.generate(
          answers: {
            cakisma_karari: {
              probabilities: {
                benimki: 0.10,
                sunucununki: 0.15,
                birlestir: 0.65,
                kullaniciya_sor: 0.08,
                hicbiri: 0.02
              }
            }
          }
        )
      }
    end

    istemci = JevIstemcisi.new(anahtar: "gizli", http_istekci: istekci, rng: Random.new(1))
    yanit = istemci.sec(@soru, @secenekler, baglam: "test")
    durum, dagilim = Karar.ayristir(yanit)

    assert_equal :tamam, durum
    assert_in_delta 0.65, dagilim.fetch(:birlestir), 0.001
  end

  def test_jev_istemcisi_cohere_yanitini_normalize_eder
    istekci = lambda do |uri, _basliklar, govde, _zaman_asimi|
      assert_equal "/v2/rerank", uri.path
      belgeler = JSON.parse(govde, symbolize_names: true).fetch(:documents)
      sonuclar = belgeler.each_with_index.map do |metin, idx|
        skor = metin.include?("Birleştir") ? 0.80 : 0.05
        { index: idx, relevance_score: skor }
      end
      { code: 200, body: JSON.generate(results: sonuclar) }
    end

    istemci = JevIstemcisi.new(saglayici: :cohere, anahtar: "k", http_istekci: istekci, rng: Random.new(2))
    yanit = istemci.sec(@soru, @secenekler, baglam: "test")
    durum, dagilim = Karar.ayristir(yanit)

    assert_equal :tamam, durum
    assert_equal :birlestir, dagilim.max_by(&:last).first
  end

  def test_jev_istemcisi_ag_hatasinda_retry_ve_cause_korur
    cagri = 0
    beklenen = []
    istekci = lambda do |_uri, _basliklar, _govde, _zaman_asimi|
      cagri += 1
      raise Net::ReadTimeout, "zaman asimi"
    end

    istemci = JevIstemcisi.new(
      anahtar: "k",
      deneme_hakki: 3,
      http_istekci: istekci,
      uyutucu: ->(sn) { beklenen << sn }
    )

    hata = assert_raises(AgHatasi) { istemci.sec(@soru, @secenekler) }
    assert_equal 3, cagri
    assert_equal [1.0, 2.0], beklenen
    assert_instance_of Net::ReadTimeout, hata.cause
  end

  def test_jev_istemcisi_429_sonrasi_basarili_olur
    cagri = 0
    beklenen = []
    istekci = lambda do |_uri, _basliklar, _govde, _zaman_asimi|
      cagri += 1
      if cagri == 1
        { code: 429, body: "rate limit", retry_after: "2" }
      else
        {
          code: 200,
          body: JSON.generate(
            answers: {
              cakisma_karari: {
                probabilities: {
                  benimki: 0.70, sunucununki: 0.10, birlestir: 0.10, kullaniciya_sor: 0.05, hicbiri: 0.05
                }
              }
            }
          )
        }
      end
    end

    istemci = JevIstemcisi.new(anahtar: "k", http_istekci: istekci, uyutucu: ->(sn) { beklenen << sn })
    yanit = istemci.sec(@soru, @secenekler)
    durum, _dagilim = Karar.ayristir(yanit)

    assert_equal :tamam, durum
    assert_equal [2.0], beklenen
  end

  def test_jev_istemcisi_gemini_generate_content_yanitini_cozer
    istekci = lambda do |uri, basliklar, govde, _zaman_asimi|
      assert_equal "/v1beta/models/gemini-test:generateContent", uri.path
      assert_equal "gemini-test", basliklar.fetch("x-goog-api-key")
      istek = JSON.parse(govde, symbolize_names: true)
      assert_includes istek.dig(:contents, 0, :parts, 0, :text), "test baglam"
      assert_equal "application/json", istek.dig(:generationConfig, :responseMimeType)
      assert_equal "object", istek.dig(:generationConfig, :responseJsonSchema, :type)
      {
        code: 200,
        body: JSON.generate(
          candidates: [
            {
              content: {
                parts: [
                  {
                    text: JSON.generate(
                      probabilities: {
                        benimki: 0.05,
                        sunucununki: 0.10,
                        birlestir: 0.10,
                        kullaniciya_sor: 0.05,
                        hicbiri: 0.70
                      }
                    )
                  }
                ]
              }
            }
          ]
        )
      }
    end

    istemci = JevIstemcisi.new(
      saglayici: :gemini,
      anahtar: "gemini-test",
      model: "gemini-test",
      http_istekci: istekci,
      rng: Random.new(3)
    )
    yanit = istemci.sec(@soru, @secenekler, baglam: "test baglam")
    durum, dagilim = Karar.ayristir(yanit)

    assert_equal :hicbiri, durum
    assert_in_delta 0.70, dagilim.fetch(:hicbiri), 0.001
  end

  def test_anahtar_yoksa_eksik_anahtar_hatasi_verir
    hata = assert_raises(EksikAnahtarHatasi) do
      JevIstemcisi.ortamdan_kur(env: {})
    end
    assert_includes hata.message, "JEV_API_KEY"
  end
end
