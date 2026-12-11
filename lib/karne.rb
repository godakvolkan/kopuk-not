# frozen_string_literal: true

require_relative "karar"

class Karne
  TurKaydi = Data.define(:blok_id, :durum, :kullanici_secimi, :dagilim, :ms, :ceza, :model_sirasi)

  attr_reader :kayitlar

  def initialize
    @kayitlar = []
  end

  # Tarif 2 (case/when + Range): Olasılık farkına göre ceza puanı kuralı.
  def self.ceza(fark)
    case fark
    when 0 then 0
    when 0...0.10 then 1
    when 0.10...0.50 then 2
    else 5
    end
  end

  def ekle(blok_id:, durum:, kullanici_secimi:, dagilim:, ms:)
    if durum == :hicbiri || durum == :hata || dagilim.nil?
      @kayitlar << TurKaydi.new(
        blok_id: blok_id,
        durum: durum,
        kullanici_secimi: kullanici_secimi,
        dagilim: dagilim,
        ms: ms,
        ceza: 0,
        model_sirasi: nil
      )
      return @kayitlar.last
    end

    siralama = Karar.siralama(dagilim)
    en_yuksek = dagilim.values.max
    fark = (en_yuksek - dagilim.fetch(kullanici_secimi, 0.0)).round(4)

    @kayitlar << TurKaydi.new(
      blok_id: blok_id,
      durum: durum,
      kullanici_secimi: kullanici_secimi,
      dagilim: dagilim,
      ms: ms,
      ceza: self.class.ceza(fark),
      model_sirasi: siralama.fetch(kullanici_secimi) { nil }
    )
    @kayitlar.last
  end

  # Tarif 3 (sum, tally, minmax_by)
  def toplam_ceza
    @kayitlar.sum(&:ceza)
  end

  def ceza_dagilimi
    @kayitlar.map(&:ceza).tally
  end

  def en_hizli_ve_en_yavas
    return nil if @kayitlar.empty?

    @kayitlar.minmax_by(&:ms).map { [it.blok_id, it.ms] }
  end

  def ortalama_ms
    return 0.0 if @kayitlar.empty?

    (@kayitlar.sum(&:ms).to_f / @kayitlar.size).round(1)
  end

  def rozetler(kaybolan_duzenleme: 0)
    kazanilan = []
    kazanilan << "Sıfır Kayıp" if kaybolan_duzenleme.zero?

    toplam = toplam_ceza
    kazanilan << if toplam.zero?
                   "Jev'in İkizi"
                 elsif toplam < 5
                   "Dengeli Editör"
                 else
                   "Asi Editör"
                 end
    kazanilan
  end

  # Tarif 1 (format + <<~ heredoc)
  def self.satir_bicimle(kayit, etiket_haritasi)
    secim_etiketi = etiket_haritasi.fetch(kayit.kullanici_secimi) { kayit.kullanici_secimi.to_s }

    if kayit.durum == :hicbiri
      return <<~SATIR
        Blok [#{kayit.blok_id}] (#{kayit.ms} ms)
          Model : Hiçbiri (cevap uydurulmadı; iki sürüm de kopya olarak korundu)
          Sen   : #{format("%-18s → ceza uygulanmadı", secim_etiketi)}
      SATIR
    end

    if kayit.durum == :hata || kayit.dagilim.nil?
      return <<~SATIR
        Blok [#{kayit.blok_id}] (#{kayit.ms} ms)
          Model : Yanıt alınamadı (fail-closed; iki sürüm de korundu)
          Sen   : #{format("%-18s → ceza uygulanmadı", secim_etiketi)}
      SATIR
    end

    model_ozet = kayit.dagilim
                      .sort_by { -it.last }
                      .first(3)
                      .map { |id, p| format("%%%d %s", (p * 100).round, etiket_haritasi.fetch(id) { id.to_s }) }
                      .join(" | ")

    sira_notu = kayit.model_sirasi ? " (modelin #{kayit.model_sirasi}. tercihi)" : ""

    <<~SATIR
      Blok [#{kayit.blok_id}] (#{kayit.ms} ms)
        Model : #{model_ozet}
        Sen   : #{format("%-18s%s → %d ceza", secim_etiketi, sira_notu, kayit.ceza)}
    SATIR
  end

  def rapor_metni(secenekler:, kaybolan_duzenleme: 0)
    etiket_haritasi = secenekler.to_h { [it.id, it.etiket] }
    satirlar = ["=== ÇAKIŞMA KARAR KARNESİ ==="]

    @kayitlar.each do |kayit|
      satirlar << self.class.satir_bicimle(kayit, etiket_haritasi)
    end

    uclar = en_hizli_ve_en_yavas
    hiz_ozeti = if uclar
                  "En hızlı: #{uclar.first[0]} (#{uclar.first[1]} ms) | En yavaş: #{uclar.last[0]} (#{uclar.last[1]} ms) | Ort: #{ortalama_ms} ms"
                else
                  "Karar ölçümü yok"
                end

    satirlar << <<~OZET
      ----------------------------------------
      Toplam ceza        : #{toplam_ceza} (dağılım: #{ceza_dagilimi})
      Kaybolan düzenleme : #{kaybolan_duzenleme} adet
      Karar süresi       : #{hiz_ozeti}
      Rozetler           : #{rozetler(kaybolan_duzenleme: kaybolan_duzenleme).join(", ")}
    OZET

    satirlar.join("\n")
  end
end
