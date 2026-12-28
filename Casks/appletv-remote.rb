cask "appletv-remote" do
  version "1.0.0"
  sha256 "d2d54a752b75cef9abed607891f2db14b491fcc21417b93a5507306957716aa4"

  url "https://github.com/KevinOBytes/appleTV-remote/releases/download/v#{version}/AppleTVRemote-#{version}-universal.dmg"
  name "AppleTV Remote"
  desc "Native macOS Apple TV remote with Bonjour discovery, trackpad clickpad, and RTI keyboard"
  homepage "https://github.com/KevinOBytes/appleTV-remote"

  depends_on macos: ">= :sequoia"

  app "AppleTVRemote.app"

  zap trash: [
    "~/Library/Preferences/com.tkoresearch.appletv-remote.plist",
    "~/Library/Caches/com.tkoresearch.appletv-remote",
  ]
end
