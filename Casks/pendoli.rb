cask "pendoli" do
  version "0.1.0"
  sha256 "a6c6f2eed7c47a6856fc11bbce82230230489a5e4b451de1992af7327fc1d443"

  url "https://github.com/kristiandrex/pendoli/releases/download/v#{version}/Pendoli.dmg"
  name "Pendoli"
  desc "Sync macOS Spaces across displays"
  homepage "https://github.com/kristiandrex/pendoli"

  depends_on macos: :sonoma

  app "Pendoli.app"

  postflight_steps do
    run "/usr/bin/xattr",
        args: ["-dr", "com.apple.quarantine", "{{appdir}}/Pendoli.app"],
        must_succeed: false
  end

  caveats <<~EOS
    This humble developer hasn't paid Apple's $99/year fee yet, so Pendoli isn't notarized.
    Enable it in System Settings > Privacy & Security > Accessibility (and re-enable after updates).
  EOS
end
