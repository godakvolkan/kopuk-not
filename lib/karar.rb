# frozen_string_literal: true

require "yaml"

class JevHatasi < StandardError; end
class AgHatasi < JevHatasi; end
class EksikAnahtarHatasi < JevHatasi; end

module Karar
  OLASILIK_TOPLAM_TOLERANSI = 0.02
  VARSAYILAN_GUVEN_ESIGI = 0.60

  Secenek = Data.define(:id, :etiket, :aciklama) do
    def initialize(id:, etiket:, aciklama: "")
      super(id: id.to_sym, etiket: etiket.to_s, aciklama: aciklama.to_s)
    end

    def to_s = etiket
  end

  def self.secenekleri_yukle(yol = File.expand_path("../data/cakisma_secenekleri.yml", __dir__))
    veri = YAML.safe_load_file(yol, symbolize_names: true)
    soru = veri.fetch(:soru).to_s.freeze
    secenekler = veri.fetch(:secenekler).map { Secenek.new(**it) }.freeze
    [soru, secenekler]
  end

  # Tarif 5 (Pattern Matching): Model yanıtını yapısına göre doğrular ve ayırır.
  # Beklenmeyen bir yapı gelirse NoMatchingPatternError ile gürültülü hata verir (fail-closed).
  def self.ayristir(yanit, guven_esigi: VARSAYILAN_GUVEN_ESIGI)
    case yanit
    in { hata: { mesaj: String => mesaj } }
      raise JevHatasi, mesaj
    in { secenekler: [*, { id: :hicbiri, olasilik: (0.50..) => _p }, *] => secenekler }
      dagilim = dagilima_cevir(secenekler)
      [:hicbiri, dagilim]
    in { secenekler: [{ id: Symbol, etiket: String, olasilik: Float }, *] => secenekler }
      dagilim = dagilima_cevir(secenekler)
      toplam = dagilim.values.sum
      if (toplam - 1.0).abs > OLASILIK_TOPLAM_TOLERANSI
        raise JevHatasi, format("Olasılık toplamı geçersiz (%.3f); karar doğrulanamadı.", toplam)
      end

      en_iyi_id, en_iyi_olasilik = dagilim.max_by(&:last)
      return [:hicbiri, dagilim] if en_iyi_id == :hicbiri
      return [:esik_alti, dagilim] if en_iyi_olasilik < guven_esigi

      [:tamam, dagilim]
    end
  end

  # Tarif 4 (sort_by + with_index(1)): Seçeneklerin model sırasını 1'den başlayarak döndürür.
  def self.siralama(dagilim)
    dagilim
      .sort_by { -it.last }
      .map(&:first)
      .each.with_index(1).to_h
  end

  # Tarif 6 (detect): İlk eşleşen seçeneği bulur.
  def self.secenek_bul(secenekler, id)
    hedef = id.to_sym
    secenekler.detect { it.id == hedef }
  end

  # Tarif 6 (filter_map): Olasılığı eşiğin üstündeki güçlü adayları tek geçişte toplar.
  def self.guclu_adaylar(secenekler, esik: 0.10)
    secenekler.filter_map { it[:etiket] if it[:olasilik] >= esik }
  end

  def self.dagilima_cevir(secenekler)
    secenekler.to_h { [it.fetch(:id).to_sym, it.fetch(:olasilik).to_f] }.freeze
  end
  private_class_method :dagilima_cevir
end
