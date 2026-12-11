# frozen_string_literal: true

require "yaml"

module NotBelgesi
  Blok = Data.define(:id, :metin, :surum, :silindi) do
    def initialize(id:, metin:, surum: 1, silindi: false)
      super(id: id.to_sym, metin: metin.to_s, surum: surum, silindi: silindi)
    end

    def silindi? = silindi

    def to_s = silindi? ? "[SİLİNDİ:#{id}]" : "[#{id} v#{surum}] #{metin}"
  end

  Duzenleme = Data.define(:id, :cihaz, :blok_id, :tur, :yeni_metin, :zaman_damgasi) do
    def initialize(id:, cihaz:, blok_id:, tur:, yeni_metin: nil, zaman_damgasi: 0)
      super(
        id: id.to_sym,
        cihaz: cihaz.to_sym,
        blok_id: blok_id.to_sym,
        tur: tur.to_sym,
        yeni_metin: yeni_metin&.to_s,
        zaman_damgasi: zaman_damgasi
      )
    end
  end

  CakismaKopyasi = Data.define(:blok_id, :cihaz, :metin, :neden) do
    def initialize(blok_id:, cihaz:, metin:, neden:)
      super(blok_id: blok_id.to_sym, cihaz: cihaz.to_sym, metin: metin.to_s, neden: neden.to_s)
    end
  end

  Not = Data.define(:baslik, :bloklar, :cakisma_kopyalari, :gecmis) do
    def initialize(baslik:, bloklar:, cakisma_kopyalari: [], gecmis: [])
      super(
        baslik: baslik.to_s,
        bloklar: bloklar.dup.freeze,
        cakisma_kopyalari: cakisma_kopyalari.dup.freeze,
        gecmis: gecmis.dup.freeze
      )
    end

    def blok_bul(blok_id)
      hedef = blok_id.to_sym
      bloklar.detect { it.id == hedef }
    end

    def blok_idleri
      bloklar.map(&:id)
    end

    def duzenleme_uygula(duzenleme)
      case duzenleme.tur
      when :guncelle
        guncelle(duzenleme.blok_id, duzenleme.yeni_metin)
      when :ekle
        ekle(duzenleme.blok_id, duzenleme.yeni_metin)
      when :sil
        sil(duzenleme.blok_id)
      else
        raise ArgumentError, "Bilinmeyen düzenleme türü: #{duzenleme.tur}"
      end
    end

    def guncelle(blok_id, yeni_metin)
      hedef = blok_id.to_sym
      mevcut = blok_bul(hedef)
      return ekle(hedef, yeni_metin) unless mevcut

      yeni_bloklar = bloklar.map do |blok|
        blok.id == hedef ? blok.with(metin: yeni_metin, surum: blok.surum + 1, silindi: false) : blok
      end
      with(bloklar: yeni_bloklar)
    end

    def ekle(blok_id, metin)
      hedef = blok_id.to_sym
      return guncelle(hedef, metin) if blok_bul(hedef)

      with(bloklar: bloklar + [Blok.new(id: hedef, metin: metin, surum: 1, silindi: false)])
    end

    def sil(blok_id)
      hedef = blok_id.to_sym
      yeni_bloklar = bloklar.map do |blok|
        blok.id == hedef ? blok.with(silindi: true, surum: blok.surum + 1) : blok
      end
      with(bloklar: yeni_bloklar)
    end

    def kopya_ekle(kopya)
      with(cakisma_kopyalari: cakisma_kopyalari + [kopya])
    end

    def gecmise_ekle(kayit)
      with(gecmis: gecmis + [kayit])
    end

    # Yapılan bir düzenlemenin son notta, çakışma kopyalarında veya geçmişte izi var mı?
    def duzenleme_korundu_mu?(duzenleme)
      blok = blok_bul(duzenleme.blok_id)

      case duzenleme.tur
      when :sil
        return true if blok&.silindi?

        kopyada_var = cakisma_kopyalari.any? { it.blok_id == duzenleme.blok_id && it.metin.include?("SİLİNDİ") }
        gecmiste_var = gecmis.any? { it.blok_id == duzenleme.blok_id && it.metin.include?("SİLİNDİ") }
        kopyada_var || gecmiste_var
      when :guncelle, :ekle
        hedef_metin = duzenleme.yeni_metin.to_s
        blokta_var = blok && !blok.silindi? && blok.metin.include?(hedef_metin)
        kopyada_var = cakisma_kopyalari.any? { it.blok_id == duzenleme.blok_id && it.metin.include?(hedef_metin) }
        gecmiste_var = gecmis.any? { it.blok_id == duzenleme.blok_id && it.metin.include?(hedef_metin) }
        Boolean(blokta_var || kopyada_var || gecmiste_var)
      else
        false
      end
    end

    def ayni_icerik?(diger)
      bloklar.map { [it.id, it.metin, it.silindi?] }.sort_by(&:first) ==
        diger.bloklar.map { [it.id, it.metin, it.silindi?] }.sort_by(&:first)
    end

    private

    def Boolean(deger)
      !!deger
    end
  end

  def self.senaryo_yukle(yol = File.expand_path("../data/senaryo.yml", __dir__))
    YAML.safe_load_file(yol, symbolize_names: true)
  end

  def self.baslangic_notu_kur(senaryo_verisi)
    not_verisi = senaryo_verisi.fetch(:baslangic_notu)
    bloklar = not_verisi.fetch(:bloklar).map { Blok.new(**it) }
    Not.new(baslik: not_verisi.fetch(:baslik), bloklar: bloklar)
  end
end
