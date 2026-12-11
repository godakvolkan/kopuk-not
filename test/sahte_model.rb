# frozen_string_literal: true

# Tarif 15 (Ördek Tipleme): JevIstemcisi ile aynı #sec arayüzünü sunar; ağa çıkmaz.
class SahteModel
  attr_reader :cagri_sayisi, :son_baglam

  def initialize(yanitlar)
    @yanitlar = yanitlar.is_a?(Array) ? yanitlar.dup : [yanitlar]
    @cagri_sayisi = 0
    @son_baglam = nil
  end

  def sec(_soru, _secenekler, baglam: "")
    @cagri_sayisi += 1
    @son_baglam = baglam
    yanit = @yanitlar.size > 1 ? @yanitlar.shift : @yanitlar.first
    raise yanit if yanit.is_a?(Exception)

    yanit
  end
end
