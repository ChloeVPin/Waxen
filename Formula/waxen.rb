class Waxen < Formula
  desc "Explain why macOS won't open an app, disk image, or installer"
  homepage "https://github.com/ChloeVPin/waxen"
  url "https://github.com/ChloeVPin/waxen/releases/download/v0.3.0/waxen-0.3.0-source.tar.gz"
  sha256 "9e29ddc4f620b869281a0aa630d49132663269dfec3c8ee446cfd9c47a85515c"
  license "MIT"
  head "https://github.com/ChloeVPin/waxen.git", branch: "main"

  depends_on macos: :ventura

  def install
    system "swift", "build", "--disable-sandbox", "-c", "release"
    bin.install ".build/release/waxen"
    bash_completion.install "completions/waxen.bash" => "waxen"
    zsh_completion.install "completions/_waxen"
    fish_completion.install "completions/waxen.fish"
    man1.install "man/waxen.1"
  end

  def caveats
    <<~EOS
      Right-click apps in Finder: waxen finder install
      Remove the Quick Action: waxen finder uninstall
      Waxen builds from source; no notarized prebuilt binary is provided.
    EOS
  end

  test do
    assert_match(/\Awaxen \d+\.\d+\.\d+/, shell_output("#{bin}/waxen --version"))
    report = JSON.parse(shell_output("#{bin}/waxen #{testpath}/Missing.app --json", 66))
    assert_equal "target_missing", report.fetch("inspectionStatus")
    assert_equal "inconclusive", report.fetch("launchStatus")
  end
end
