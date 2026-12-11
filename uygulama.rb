# frozen_string_literal: true

$LOAD_PATH.unshift(File.expand_path("lib", __dir__))

require "cli"
require "jev_istemcisi"

if ARGV.include?("yardim") || ARGV.include?("--help") || ARGV.include?("-h")
  CLI.new(model: nil).yardim_yazdir
  exit 0
end

# Tarif 13 (ENV.fetch + abort): Anahtar yoksa çıkış kodu 1 ile anlaşılır mesaj verir.
begin
  istemci = JevIstemcisi.ortamdan_kur
rescue EksikAnahtarHatasi => e
  abort e.message
end

CLI.new(model: istemci).calistir(ARGV)
