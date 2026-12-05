class Slpaste < Formula
  desc "pbpaste for your current macOS text selection (AX-first, non-destructive, launcher-aware)"
  homepage "https://github.com/marqueymarc/slpaste"
  url "https://github.com/marqueymarc/slpaste/releases/download/v0.1.0/slpaste-0.1.0-macos-universal.tar.gz"
  sha256 "ff3de50388f8146f854da3aa3d7fb2ac125e9bb8643c9d1595032fc2e14f1417"
  license "MIT"
  version "0.1.0"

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
