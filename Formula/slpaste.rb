class Slpaste < Formula
  desc "Selection paste CLI for macOS (pbpaste for highlighted text)"
  homepage "https://github.com/marqueymarc/slpaste"
  url "https://github.com/marqueymarc/slpaste/releases/download/v0.1.0/slpaste-0.1.0-macos-universal.tar.gz"
  sha256 "d4846c04eae77518e6ba4ae2d009ea81f873716968b417b8983c36ec0c1a4dd6"
  license "MIT"

  depends_on :macos

  def install
    bin.install "slpaste"
  end

  def caveats
    <<~EOS
      macOS checks Accessibility permission against the parent app that invokes slpaste
      (e.g. Raycast, Alfred, Terminal, iTerm2) — not slpaste itself.
      Enable it in: System Settings -> Privacy & Security -> Accessibility.
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/slpaste --version")
  end
end
