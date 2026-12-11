# frozen_string_literal: true

require_relative "not_belgesi"

class Cihaz
  attr_reader :ad, :not_belgesi, :base_not, :kabul_edilenler, :reddedilenler

  def initialize(ad:, not_belgesi:, cevrimici: false)
    @ad = ad.to_sym
    @not_belgesi = not_belgesi
    @base_not = nil
    @cevrimici = cevrimici
    @kabul_edilenler = []
    @reddedilenler = []
  end

  def cevrimici? = @cevrimici

  # TRIZ #10 Ön eylem: Çevrimdışına geçmeden önce son ortak sürüm (base) saklanır.
  def cevrimdisina_gec(base_sakla: true)
    @base_not = @not_belgesi if base_sakla
    @cevrimici = false
  end

  def cevrimici_ol
    @cevrimici = true
  end

  def duzenle(duzenleme, cevrimdisi_izin: true)
    if !@cevrimici && !cevrimdisi_izin
      @reddedilenler << duzenleme
      return false
    end

    @not_belgesi = @not_belgesi.duzenleme_uygula(duzenleme)
    @kabul_edilenler << duzenleme
    true
  end

  def notu_guncelle(yeni_not)
    @not_belgesi = yeni_not
    @base_not = yeni_not if @cevrimici
  end

  def toplam_duzenleme_talebi
    @kabul_edilenler.size + @reddedilenler.size
  end
end

class SenaryoUretici
  SenaryoPaketi = Data.define(:tohum, :baslangic_notu, :telefon_duzenlemeleri, :bilgisayar_duzenlemeleri)

  def self.uret(senaryo_verisi:, tohum:, duzenleme_sayisi: nil)
    rng = Random.new(tohum)
    baslangic = NotBelgesi.baslangic_notu_kur(senaryo_verisi)
    adet = duzenleme_sayisi || senaryo_verisi.fetch(:varsayilanlar).fetch(:duzenleme_sayisi)
    havuz = senaryo_verisi.fetch(:duzenleme_havuzu)
    ek_bloklar = senaryo_verisi.fetch(:ek_bloklar)
    blok_idleri = baslangic.blok_idleri

    # Çakışma üretecek 2 ortak blok + farklı bloklara dağılan düzenlemeler seçilir
    karisik = blok_idleri.shuffle(random: rng)
    ortak_sayisi = [2, karisik.size].min
    ortak_bloklar = karisik.first(ortak_sayisi)
    kalan_bloklar = karisik.drop(ortak_sayisi)

    tel_bloklar = ortak_bloklar + kalan_bloklar.each_with_index.filter_map { |b, i| b if i.even? }
    pc_bloklar = ortak_bloklar + kalan_bloklar.each_with_index.filter_map { |b, i| b if i.odd? }

    telefon_duzenlemeleri = cihaz_duzenlemeleri_uret(
      cihaz: :telefon,
      hedef_bloklar: tel_bloklar,
      havuz: havuz,
      ekler: ek_bloklar.fetch(:telefon),
      adet: adet,
      rng: rng,
      baslangic_zaman: 10
    )

    bilgisayar_duzenlemeleri = cihaz_duzenlemeleri_uret(
      cihaz: :bilgisayar,
      hedef_bloklar: pc_bloklar,
      havuz: havuz,
      ekler: ek_bloklar.fetch(:bilgisayar),
      adet: adet,
      rng: rng,
      baslangic_zaman: 12
    )

    SenaryoPaketi.new(
      tohum: tohum,
      baslangic_notu: baslangic,
      telefon_duzenlemeleri: telefon_duzenlemeleri.freeze,
      bilgisayar_duzenlemeleri: bilgisayar_duzenlemeleri.freeze
    )
  end

  def self.cihaz_duzenlemeleri_uret(cihaz:, hedef_bloklar:, havuz:, ekler:, adet:, rng:, baslangic_zaman:)
    duzenlemeler = []
    zaman = baslangic_zaman
    eklenen_sayisi = 0

    hedef_bloklar.each_with_index do |blok_id, idx|
      break if duzenlemeler.size >= adet - 1

      secenekler = havuz.fetch(blok_id).fetch(cihaz)
      metin = secenekler[rng.rand(secenekler.size)]
      duzenlemeler << NotBelgesi::Duzenleme.new(
        id: :"#{cihaz}_d#{idx + 1}",
        cihaz: cihaz,
        blok_id: blok_id,
        tur: :guncelle,
        yeni_metin: metin,
        zaman_damgasi: zaman
      )
      zaman += rng.rand(2..5)
    end

    while duzenlemeler.size < adet && eklenen_sayisi < ekler.size
      ek = ekler[eklenen_sayisi]
      eklenen_sayisi += 1
      duzenlemeler << NotBelgesi::Duzenleme.new(
        id: :"#{cihaz}_ek#{eklenen_sayisi}",
        cihaz: cihaz,
        blok_id: ek.fetch(:id),
        tur: :ekle,
        yeni_metin: ek.fetch(:metin),
        zaman_damgasi: zaman
      )
      zaman += rng.rand(2..5)
    end

    duzenlemeler
  end
  private_class_method :cihaz_duzenlemeleri_uret
end
