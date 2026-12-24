class Waxen < Formula
  desc "Find out why macOS won't open an app, disk image or installer"
  homepage "https://github.com/ChloeVPin/Waxen"
  url "https://github.com/ChloeVPin/Waxen/releases/download/v0.4.0/waxen-0.4.0-source.tar.gz"
  sha256 "28dc435c812fd6c611032c3477dc658436e52b5fac4070af227005cf95f73a33"
  license "MIT"
  head "https://github.com/ChloeVPin/Waxen.git", branch: "main"

  depends_on macos: :ventura

  def install
    system "swift", "build", "--disable-sandbox", "-c", "release"
    bin.install ".build/release/waxen"

    # 0.3.0 keeps these two folders at the top. 0.4.0 and main keep them in share.
    extras = buildpath/"share"
    extras = buildpath unless extras.directory?
    bash_completion.install extras/"completions/waxen.bash" => "waxen"
    zsh_completion.install extras/"completions/_waxen"
    fish_completion.install extras/"completions/waxen.fish"
    man1.install extras/"man/waxen.1"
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
