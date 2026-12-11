# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "uri"
require_relative "karar"

# TRIZ #24 Aracı: Karar modeli sağlayıcısını (Jev / Cohere / Gemini) tek bir arayüz arkasına alır.
class JevIstemcisi
  SAGLAYICILAR = {
    jev: {
      url: "https://api.typesafe.ai/v1/systemone",
      model: "jev-latest",
      etiket: "TypeSafe Jev"
    }.freeze,
    cohere: {
      url: "https://api.cohere.com/v2/rerank",
      model: "rerank-v3.5",
      etiket: "Cohere Rerank"
    }.freeze,
    gemini: {
      url: "https://generativelanguage.googleapis.com/v1beta",
      model: "gemini-3.5-flash-lite",
      etiket: "Google Gemini"
    }.freeze
  }.freeze

  VARSAYILAN_ZAMAN_ASIMI = 8
  VARSAYILAN_DENEME_HAKKI = 3
  VARSAYILAN_BEKLEME = 1.0
  YENIDEN_DENENECEK_KOD = 429
  SORU_ANAHTARI = :cakisma_karari

  attr_reader :saglayici, :model

  def self.ortamdan_kur(env: ENV, **kwargs)
    if (anahtar = bos_olmayan(env, "JEV_API_KEY"))
      new(
        saglayici: :jev,
        anahtar: anahtar,
        api_url: env.fetch("JEV_API_URL") { SAGLAYICILAR.fetch(:jev).fetch(:url) },
        model: env.fetch("JEV_MODEL") { SAGLAYICILAR.fetch(:jev).fetch(:model) },
        **kwargs
      )
    elsif (anahtar = bos_olmayan(env, "COHERE_API_KEY"))
      new(
        saglayici: :cohere,
        anahtar: anahtar,
        api_url: env.fetch("COHERE_API_URL") { SAGLAYICILAR.fetch(:cohere).fetch(:url) },
        model: env.fetch("COHERE_MODEL") { SAGLAYICILAR.fetch(:cohere).fetch(:model) },
        **kwargs
      )
    elsif (anahtar = bos_olmayan(env, "GEMINI_API_KEY"))
      new(
        saglayici: :gemini,
        anahtar: anahtar,
        api_url: env.fetch("GEMINI_API_URL") { SAGLAYICILAR.fetch(:gemini).fetch(:url) },
        model: env.fetch("GEMINI_MODEL") { SAGLAYICILAR.fetch(:gemini).fetch(:model) },
        **kwargs
      )
    else
      raise EksikAnahtarHatasi, eksik_anahtar_mesaji
    end
  end

  def self.eksik_anahtar_mesaji
    <<~MESAJ.chomp
      API anahtarı tanımlı değil (JEV_API_KEY, COHERE_API_KEY veya GEMINI_API_KEY).
      Yalnızca kendi kabuğunuzda tanımlayın:
        PowerShell: $env:JEV_API_KEY="..."      # veya $env:COHERE_API_KEY="..."
        Bash/Zsh:   export JEV_API_KEY="..."    # veya export COHERE_API_KEY="..."
      Anahtarı koda, README'ye veya git geçmişine yazmayın.
    MESAJ
  end

  def self.bos_olmayan(env, anahtar)
    deger = env.fetch(anahtar) { "" }.to_s.strip
    deger.empty? ? nil : deger
  end
  private_class_method :bos_olmayan

  def initialize(
    anahtar:,
    saglayici: :jev,
    api_url: nil,
    model: nil,
    zaman_asimi: VARSAYILAN_ZAMAN_ASIMI,
    deneme_hakki: VARSAYILAN_DENEME_HAKKI,
    bekleme_sn: VARSAYILAN_BEKLEME,
    http_istekci: nil,
    uyutucu: nil,
    rng: Random.new
  )
    varsayilan = SAGLAYICILAR.fetch(saglayici)
    @saglayici = saglayici
    @anahtar = anahtar
    @model = model || varsayilan.fetch(:model)
    @uri = URI.parse(api_url || varsayilan.fetch(:url))
    @uri = gemini_generate_content_uri(@uri, @model) if @saglayici == :gemini
    @zaman_asimi = zaman_asimi
    @deneme_hakki = deneme_hakki
    @bekleme_sn = bekleme_sn
    @http_istekci = http_istekci || method(:varsayilan_http_istegi)
    @uyutucu = uyutucu || ->(sn) { sleep(sn) }
    @rng = rng
  end

  def saglayici_etiketi
    SAGLAYICILAR.fetch(@saglayici).fetch(:etiket)
  end

  # Tarif 9 (rescue / retry / cause): Geçici ağ hatalarında yeniden dener; kök nedeni .cause ile korur.
  def sec(soru, secenekler, baglam: "")
    karisik_secenekler = secenekler.shuffle(random: @rng)
    govde = JSON.generate(istek_govdesi_kur(soru: soru, secenekler: karisik_secenekler, baglam: baglam))

    deneme = 0
    begin
      deneme += 1
      yanit = @http_istekci.call(@uri, istek_basliklari, govde, @zaman_asimi)
      kod = http_kodu(yanit.fetch(:code))

      if kod == YENIDEN_DENENECEK_KOD && deneme < @deneme_hakki
        @uyutucu.call(bekleme_suresi(yanit, deneme))
        return sec_yeniden(soru, secenekler, baglam, deneme, karisik_secenekler, govde)
      end

      yaniti_cevir(yanit, secenekler, karisik_secenekler)
    rescue Net::OpenTimeout, Net::ReadTimeout, Timeout::Error, SocketError,
           Errno::ECONNREFUSED, Errno::ECONNRESET, Errno::EHOSTUNREACH, OpenSSL::SSL::SSLError => e
      if deneme < @deneme_hakki
        @uyutucu.call(@bekleme_sn * deneme)
        retry
      end
      raise AgHatasi, "Karar modeline ulaşılamadı (#{e.class}). Bağlantınızı kontrol edin."
    end
  end

  private

  def sec_yeniden(_soru, secenekler, _baglam, deneme, karisik_secenekler, govde)
    loop do
      deneme += 1
      yanit = @http_istekci.call(@uri, istek_basliklari, govde, @zaman_asimi)
      kod = http_kodu(yanit.fetch(:code))
      return yaniti_cevir(yanit, secenekler, karisik_secenekler) unless kod == YENIDEN_DENENECEK_KOD && deneme < @deneme_hakki

      @uyutucu.call(bekleme_suresi(yanit, deneme))
    end
  end

  def bekleme_suresi(yanit, deneme)
    retry_after = yanit.is_a?(Hash) ? yanit[:retry_after] : nil
    if retry_after
      sn = retry_after.to_f
      return sn if sn.positive?
    end
    @bekleme_sn * deneme
  end

  def istek_basliklari
    temel = {
      "Content-Type" => "application/json",
      "Accept" => "application/json"
    }

    case @saglayici
    when :gemini
      temel.merge("x-goog-api-key" => @anahtar)
    else
      temel.merge("Authorization" => "Bearer #{@anahtar}")
    end
  end

  def istek_govdesi_kur(soru:, secenekler:, baglam:)
    case @saglayici
    when :cohere
      {
        model: @model,
        query: "#{soru}\n#{baglam}",
        documents: secenekler.map { "#{it.etiket} — #{it.aciklama}" }
      }
    when :gemini
      {
        contents: [
          {
            role: "user",
            parts: [{ text: gemini_istem_metni(soru, secenekler, baglam) }]
          }
        ],
        generationConfig: {
          responseMimeType: "application/json",
          responseJsonSchema: gemini_json_semasi(secenekler)
        }
      }
    else
      {
        model: @model,
        state: baglam.to_s,
        questions: {
          SORU_ANAHTARI => {
            type: "choice",
            instructions: soru.to_s,
            criteria: kriter_haritasi(secenekler)
          }
        }
      }
    end
  end

  def kriter_haritasi(secenekler)
    secenekler.each_with_object({}) do |secenek, harita|
      harita[secenek.id] = "#{secenek.etiket} — #{secenek.aciklama}"
    end
  end

  def gemini_generate_content_uri(uri, model)
    return uri if uri.path.end_with?(":generateContent")

    uri.dup.tap do |generate_uri|
      model_path = URI::DEFAULT_PARSER.escape(model.to_s)
      generate_uri.path = "#{generate_uri.path.chomp("/")}/models/#{model_path}:generateContent"
    end
  end

  def gemini_istem_metni(soru, secenekler, baglam)
    secenek_metni = secenekler.map do |secenek|
      "- #{secenek.id}: #{secenek.etiket} — #{secenek.aciklama}"
    end.join("\n")

    <<~ISTEM
      #{soru}

      Çakışma bağlamı:
      #{baglam}

      Seçenekler:
      #{secenek_metni}

      Her seçenek için 0 ile 1 arasında olasılık ver. Olasılıkların toplamı 1 olmalı.
      Yalnızca tanımlanan JSON şemasına uygun JSON üret.
    ISTEM
  end

  def gemini_json_semasi(secenekler)
    olasiliklar = secenekler.to_h do |secenek|
      [secenek.id.to_s, { type: "number", minimum: 0, maximum: 1 }]
    end

    {
      type: "object",
      properties: {
        probabilities: {
          type: "object",
          properties: olasiliklar,
          required: secenekler.map { it.id.to_s },
          additionalProperties: false
        }
      },
      required: ["probabilities"],
      additionalProperties: false
    }
  end

  def yaniti_cevir(yanit, secenekler, karisik_secenekler)
    kod = http_kodu(yanit.fetch(:code))
    unless kod.between?(200, 299)
      return { hata: { mesaj: "Karar modeli doğrulanamadı (HTTP #{kod})." } }
    end

    cozulmus = JSON.parse(yanit.fetch(:body).to_s, symbolize_names: true)
    ham_olasiliklar = olasiliklari_cikar(cozulmus, karisik_secenekler)
    beklenen_idler = secenekler.map(&:id)

    unless gecerli_olasiliklar?(ham_olasiliklar, beklenen_idler)
      return { hata: { mesaj: "Model yanıtı beklenen seçenek dağılımıyla uyuşmadı." } }
    end

    sonuc_secenekleri = secenekler.map do |secenek|
      {
        id: secenek.id,
        etiket: secenek.etiket,
        olasilik: ham_olasiliklar.fetch(secenek.id).to_f
      }
    end

    { secenekler: sonuc_secenekleri }
  rescue JSON::ParserError, KeyError, TypeError
    { hata: { mesaj: "Model yanıtı JSON olarak ayrıştırılamadı." } }
  end

  def olasiliklari_cikar(cozulmus, karisik_secenekler)
    case @saglayici
    when :cohere
      cohere_olasiliklari(cozulmus, karisik_secenekler)
    when :gemini
      gemini_olasiliklari(cozulmus)
    else
      cozulmus.dig(:answers, SORU_ANAHTARI, :probabilities)
    end
  end

  def gemini_olasiliklari(cozulmus)
    metin = cozulmus.dig(:candidates, 0, :content, :parts, 0, :text)
    return nil unless metin.is_a?(String)

    JSON.parse(metin, symbolize_names: true).fetch(:probabilities)
  end

  def cohere_olasiliklari(cozulmus, karisik_secenekler)
    sonuclar = cozulmus.fetch(:results)
    return nil unless sonuclar.is_a?(Array) && sonuclar.size == karisik_secenekler.size

    skorlar = {}
    sonuclar.each do |oge|
      return nil unless oge.is_a?(Hash)

      indeks = oge.fetch(:index)
      skor = oge.fetch(:relevance_score)
      return nil unless indeks.is_a?(Integer) && indeks.between?(0, karisik_secenekler.size - 1)
      return nil unless skor.is_a?(Numeric) && skor.finite? && skor.between?(0.0, 1.0)

      id = karisik_secenekler.fetch(indeks).id
      return nil if skorlar.key?(id)

      skorlar[id] = skor.to_f
    end

    toplam = skorlar.values.sum
    return nil unless toplam.positive?

    skorlar.transform_values { it / toplam }
  end

  def gecerli_olasiliklar?(ham, beklenen_idler)
    return false unless ham.is_a?(Hash)
    return false unless ham.keys.sort == beklenen_idler.sort

    degerler = ham.values
    return false unless degerler.all? { it.is_a?(Numeric) && it.finite? && it.between?(0.0, 1.0) }

    (degerler.sum(&:to_f) - 1.0).abs <= Karar::OLASILIK_TOPLAM_TOLERANSI
  end

  def varsayilan_http_istegi(uri, basliklar, govde, zaman_asimi)
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = (uri.scheme == "https")
    http.open_timeout = zaman_asimi
    http.read_timeout = zaman_asimi

    istek = Net::HTTP::Post.new(uri.request_uri, basliklar)
    istek.body = govde

    yanit = http.request(istek)
    { code: http_kodu(yanit.code), body: yanit.body, retry_after: yanit["retry-after"] }
  end

  def http_kodu(deger)
    Integer(deger.to_s, 10, exception: false) || 0
  end
end
