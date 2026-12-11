# frozen_string_literal: true

require_relative "cihaz"
require_relative "jev_istemcisi"
require_relative "karar"
require_relative "karne"
require_relative "not_belgesi"
require_relative "olcum"
require_relative "stratejiler/kilitli"
require_relative "stratejiler/son_yazan_kazanir"
require_relative "stratejiler/uc_yonlu_birlestirme"

class CLI
  def initialize(model:, girdi: $stdin, cikti: $stdout, senaryo_verisi: nil, soru: nil, secenekler: nil)
    @model = model
    @girdi = girdi
    @cikti = cikti
    @senaryo_verisi = senaryo_verisi || NotBelgesi.senaryo_yukle
    yuklenen_soru, yuklenen_secenekler = Karar.secenekleri_yukle
    @soru = soru || yuklenen_soru
    @secenekler = secenekler || yuklenen_secenekler
  end

  # Tarif 14 (loop + Integer(..., 10, exception: false)): Geçersiz girdide sessiz 0 yok, tekrar sorar.
  def self.sec(adaylar, girdi: $stdin, cikti: $stdout)
    adaylar.each.with_index(1) { |aday, i| cikti.puts "  #{i}) #{aday}" }
    loop do
      cikti.print "> "
      satir = girdi.gets or return nil
      no = Integer(satir.strip, 10, exception: false)
      return adaylar[no - 1] if no&.between?(1, adaylar.size)

      cikti.puts "1-#{adaylar.size} arası bir sayı girin."
    end
  end

  def calistir(argv = [])
    komut = argv.first || "demo"

    case komut
    when "demo"
      tohum = bayrak_oku(argv, "--tohum", 1) { Integer(it, 10, exception: false) || 1 }
      esik = bayrak_oku(argv, "--esik", Karar::VARSAYILAN_GUVEN_ESIGI) { Float(it, exception: false) || Karar::VARSAYILAN_GUVEN_ESIGI }
      demo_calistir(tohum: tohum, guven_esigi: esik)
    when "olc"
      kosu = bayrak_oku(argv, "--kosu", 5) { Integer(it, 10, exception: false) || 5 }
      esik = bayrak_oku(argv, "--esik", Karar::VARSAYILAN_GUVEN_ESIGI) { Float(it, exception: false) || Karar::VARSAYILAN_GUVEN_ESIGI }
      olcum_calistir(kosu_sayisi: [kosu, 1].max, guven_esigi: esik)
    when "esik"
      kosu = bayrak_oku(argv, "--kosu", 5) { Integer(it, 10, exception: false) || 5 }
      esik_karsilastir(kosu_sayisi: [kosu, 1].max)
    when "yardim", "--help", "-h"
      yardim_yazdir
    else
      @cikti.puts "Bilinmeyen komut: #{komut}"
      yardim_yazdir
    end
  end

  # Canlı demo: TRIZ #10 + #1 ile çakışmayan blokları otomatik birleştirir,
  # gerçek çakışmalarda Jev'i arka planda Thread ile çağırıp kullanıcıyla yarıştırır.
  def demo_calistir(tohum: 1, guven_esigi: Karar::VARSAYILAN_GUVEN_ESIGI)
    senaryo = SenaryoUretici.uret(senaryo_verisi: @senaryo_verisi, tohum: tohum)
    telefon = Cihaz.new(ad: :telefon, not_belgesi: senaryo.baslangic_notu)
    bilgisayar = Cihaz.new(ad: :bilgisayar, not_belgesi: senaryo.baslangic_notu)

    telefon.cevrimdisina_gec(base_sakla: true)
    bilgisayar.cevrimdisina_gec(base_sakla: true)
    senaryo.telefon_duzenlemeleri.each { telefon.duzenle(it, cevrimdisi_izin: true) }
    senaryo.bilgisayar_duzenlemeleri.each { bilgisayar.duzenle(it, cevrimdisi_izin: true) }
    telefon.cevrimici_ol
    bilgisayar.cevrimici_ol

    @cikti.puts <<~BASLIK
      ============================================================
      kopuk-not · VAKA #22 — ÇEVRİMDIŞI NOT ÇAKIŞMA SİMÜLATÖRÜ
      Not: #{senaryo.baslangic_notu.baslik} (tohum: #{tohum}, güven eşiği: %#{(guven_esigi * 100).round})
      ============================================================
      Telefon çevrimdışı #{telefon.kabul_edilenler.size} düzenleme, bilgisayar #{bilgisayar.kabul_edilenler.size} düzenleme yaptı.
      TRIZ #10 (Ön eylem: base saklandı) + #1 (Bölümleme: blok bazlı 3 yönlü birleştirme) çalışıyor...
    BASLIK

    cakismalar, otomatik_sayisi = cakismalari_tara(
      base: telefon.base_not,
      telefon_not: telefon.not_belgesi,
      bilgisayar_not: bilgisayar.not_belgesi
    )

    @cikti.puts "Otomatik çözülen blok sayısı (Jev çağrısız): #{otomatik_sayisi}"
    @cikti.puts "Gerçek çakışma sayısı (Jev karar noktası)  : #{cakismalar.size}\n\n"

    karne = Karne.new
    birlestirici = Stratejiler::UcYonluBirlestirme.new(
      model: @model,
      soru: @soru,
      secenekler: @secenekler,
      guven_esigi: guven_esigi
    )

    cakismalar.each_with_index do |cakisma, idx|
      @cikti.puts <<~CAKISMA
        --- Çakışma #{idx + 1}/#{cakismalar.size}: Blok [#{cakisma.blok_id}] ---
          Base (ortak) : #{cakisma.base_metin}
          Telefon      : #{cakisma.telefon_metin}
          Bilgisayar   : #{cakisma.bilgisayar_metin}

        #{@soru}
      CAKISMA

      baglam = birlestirici.cakisma_baglami(cakisma)

      # Tarif 8 (Thread#value): Kullanıcı düşünürken Jev çağrısı arka planda koşar.
      is_parcacigi = Thread.new do
        Olcum.olc { @model.sec(@soru, @secenekler, baglam: baglam) }
      end
      is_parcacigi.report_on_exception = false

      secilen = self.class.sec(@secenekler, girdi: @girdi, cikti: @cikti)
      if secilen.nil?
        @cikti.puts "\nGirdi sonlandı, demo durduruldu."
        return karne
      end

      durum, dagilim, ms, hata_mesaji = thread_sonucunu_al(is_parcacigi, guven_esigi)

      if durum == :hata
        @cikti.puts "\n[UYARI] Model hatası (#{ms} ms): #{hata_mesaji}"
        @cikti.puts "TRIZ #11 Önceden önlem: İki sürüm de çakışma kopyası olarak korundu.\n\n"
      elsif durum == :hicbiri
        @cikti.puts "\n[MODEL: HİÇBİRİ] (#{ms} ms) Model hiçbir seçeneği uygun bulmadı; cevap uydurulmadı."
        @cikti.puts "TRIZ #11 Önceden önlem: İki sürüm de çakışma kopyası olarak korundu.\n\n"
      elsif durum == :esik_alti
        en_iyi_id, en_iyi_p = dagilim.max_by(&:last)
        @cikti.puts format("\n[EŞİK ALTI] (%d ms) En yüksek olasılık %%%d (%s) < %%%d eşiği → Karar sana bırakıldı.\n\n",
                           ms, (en_iyi_p * 100).round, en_iyi_id, (guven_esigi * 100).round)
      else
        @cikti.puts "\n[MODEL YANITI ALINDI] Karar süresi: #{ms} ms\n\n"
      end

      karne.ekle(
        blok_id: cakisma.blok_id,
        durum: durum,
        kullanici_secimi: secilen.id,
        dagilim: dagilim,
        ms: ms
      )
    end

    @cikti.puts karne.rapor_metni(secenekler: @secenekler, kaybolan_duzenleme: 0)
    karne
  end

  def olcum_calistir(kosu_sayisi: 5, guven_esigi: Karar::VARSAYILAN_GUVEN_ESIGI)
    tohumlar = (1..kosu_sayisi).to_a
    senaryolar = tohumlar.map { SenaryoUretici.uret(senaryo_verisi: @senaryo_verisi, tohum: it) }

    stratejiler = [
      Stratejiler::Kilitli.new,
      Stratejiler::SonYazanKazanir.new,
      Stratejiler::UcYonluBirlestirme.new(
        model: @model,
        soru: @soru,
        secenekler: @secenekler,
        guven_esigi: guven_esigi
      )
    ]

    ozetler = stratejiler.map do |strateji|
      sonuclar = senaryolar.map { strateji.calistir(it) }
      Olcum.ozetle(sonuclar)
    end

    @cikti.puts "=== ÖNCESİ / SONRASI ÖLÇÜM TABLOSU (#{kosu_sayisi} koşu, tohum: 1..#{kosu_sayisi}, eşik: %#{(guven_esigi * 100).round}) ==="
    @cikti.puts Olcum.tablo_bicimle(ozetler)
    ozetler
  end

  def esik_karsilastir(kosu_sayisi: 5, esikler: [0.50, 0.60, 0.75])
    tohumlar = (1..kosu_sayisi).to_a
    senaryolar = tohumlar.map { SenaryoUretici.uret(senaryo_verisi: @senaryo_verisi, tohum: it) }

    @cikti.puts "=== GÜVEN EŞİĞİ DUYARLILIK ÖLÇÜMÜ (#{kosu_sayisi} koşu) ==="
    @cikti.puts "| Güven Eşiği | Kaybolan Düzenleme | Kullanıcıya Düşen (ort) | Jev Çağrısı (ort) | Karar Süresi (ms) |"
    @cikti.puts "|---:|---:|---:|---:|---:|"

    esikler.map do |esik|
      strateji = Stratejiler::UcYonluBirlestirme.new(
        model: @model,
        soru: @soru,
        secenekler: @secenekler,
        guven_esigi: esik
      )
      ozet = Olcum.ozetle(senaryolar.map { strateji.calistir(it) })
      ms_metin = ozet.karar_ms_ort ? format("%.1f (%d–%d)", ozet.karar_ms_ort, ozet.karar_ms_min, ozet.karar_ms_maks) : "—"
      @cikti.puts format("| %%%d | %.2f | %.2f | %.2f | %s |",
                         (esik * 100).round, ozet.kaybolan_ort, ozet.kullaniciya_dusen_ort, ozet.jev_cagri_ort, ms_metin)
      ozet
    end
  end

  def yardim_yazdir
    @cikti.puts <<~YARDIM
      Kullanım:
        ruby uygulama.rb                      # Canlı etkileşimli çakışma demosu + karne + ms
        ruby uygulama.rb demo --tohum 2       # Belirli tohumla demo
        ruby uygulama.rb olc --kosu 5         # 3 strateji × 5 koşu ölçüm tablosu
        ruby uygulama.rb esik --kosu 5        # Güven eşiği (0.50 / 0.60 / 0.75) karşılaştırması
    YARDIM
  end

  private

  def thread_sonucunu_al(is_parcacigi, guven_esigi)
    ham_yanit, ms = is_parcacigi.value
    durum, dagilim = Karar.ayristir(ham_yanit, guven_esigi: guven_esigi)
    [durum, dagilim, ms, nil]
  rescue JevHatasi => e
    [:hata, nil, 0, e.message]
  end

  def cakismalari_tara(base:, telefon_not:, bilgisayar_not:)
    tum_idler = (base.blok_idleri + telefon_not.blok_idleri + bilgisayar_not.blok_idleri).uniq
    cakismalar = []
    otomatik_sayisi = 0

    tum_idler.each do |blok_id|
      b = base.blok_bul(blok_id)
      t = telefon_not.blok_bul(blok_id)
      p_blok = bilgisayar_not.blok_bul(blok_id)

      t_degisti = blok_degisti?(b, t)
      p_degisti = blok_degisti?(b, p_blok)

      if t_degisti && p_degisti && blok_degisti?(t, p_blok)
        cakismalar << Stratejiler::UcYonluBirlestirme::Cakisma.new(
          blok_id: blok_id,
          base_metin: b ? b.metin : "(yok)",
          telefon_metin: t ? (t.silindi? ? "[SİLİNDİ]" : t.metin) : "(yok)",
          bilgisayar_metin: p_blok ? (p_blok.silindi? ? "[SİLİNDİ]" : p_blok.metin) : "(yok)"
        )
      elsif t_degisti || p_degisti
        otomatik_sayisi += 1
      end
    end

    [cakismalar, otomatik_sayisi]
  end

  def blok_degisti?(a, b)
    return false if a.nil? && b.nil?
    return true if a.nil? || b.nil?

    a.metin != b.metin || a.silindi? != b.silindi?
  end

  def bayrak_oku(argv, bayrak, varsayilan)
    idx = argv.index(bayrak)
    return varsayilan unless idx && argv[idx + 1]

    yield(argv[idx + 1])
  end
end
