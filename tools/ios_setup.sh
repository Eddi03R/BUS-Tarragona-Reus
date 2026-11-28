#!/usr/bin/env bash
# Prepara il progetto iOS (ios/ non è nel repo: lo genera flutter create) e applica
# le impostazioni di ErasBus Tarragona. Va lanciato dalla radice del repo su macOS.
set -euo pipefail

BUNDLE_ID="app.lumelabs.bustarragona"
TEAM_ID="2Z2S5SNBUL"
ADMOB_APP_ID="ca-app-pub-3708488192021794~5959288041"

flutter create --platforms=ios --org app.lumelabs --project-name reus_tarragona_bus .

PBX=ios/Runner.xcodeproj/project.pbxproj
# Bundle ID (prima i test, poi l'app) e versione minima di iOS (richiesta da Firebase).
sed -i '' -E "s/(PRODUCT_BUNDLE_IDENTIFIER = )app\.lumelabs\.[^;.]*\.RunnerTests;/\1${BUNDLE_ID}.RunnerTests;/" "$PBX"
sed -i '' -E "s/(PRODUCT_BUNDLE_IDENTIFIER = )app\.lumelabs\.[^;.]*;/\1${BUNDLE_ID};/" "$PBX"
sed -i '' -E "s/IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;/IPHONEOS_DEPLOYMENT_TARGET = 15.0;/" "$PBX"
# Solo iPhone: con l'iPad Apple chiederebbe anche gli screenshot dell'iPad.
sed -i '' -E 's/TARGETED_DEVICE_FAMILY = "1,2";/TARGETED_DEVICE_FAMILY = 1;/' "$PBX"
if [ -f ios/Podfile ]; then
  sed -i '' -E "s/^# *platform :ios, .*/platform :ios, '15.0'/" ios/Podfile
fi

# Info.plist
PL=ios/Runner/Info.plist
pb() { /usr/libexec/PlistBuddy -c "$1" "$PL" 2>/dev/null || true; }
pb "Delete :CFBundleDisplayName"
pb "Add :CFBundleDisplayName string 'ErasBus Tarragona'"
pb "Add :GADApplicationIdentifier string ${ADMOB_APP_ID}"
pb "Add :ITSAppUsesNonExemptEncryption bool false"
pb "Add :firebase_performance_collection_enabled bool false"
pb "Add :NSUserTrackingUsageDescription string 'This identifier is used to show you more relevant ads. The app is free to use either way.'"
pb "Add :NSLocationWhenInUseUsageDescription string 'Your location is used to find the nearest bus stops and plan your trip.'"
pb "Add :NSLocationAlwaysAndWhenInUseUsageDescription string 'Your location is used to find the nearest bus stops and plan your trip.'"
pb "Add :CFBundleLocalizations array"
i=0; for l in it en es ca de; do pb "Add :CFBundleLocalizations:$i string $l"; i=$((i+1)); done
pb "Add :SKAdNetworkItems array"
i=0
for id in cstr6suwn9 4fzdc2evr5 2fnua5tdw4 ydx93a7ass 5a6flpkh64 p78axxw29g v72qych5uu ludvb6z3bs cp8zw746q7 3sh42y64q3 c6k4g5qg8m s39g8k73mm 3qy4746246 f38h382jlk hs6bdukanm v4nxqhlyqp wzmmz9fp6w yclnxrl5pm t38b2kh725 7ug5zh24hu gta9lk7p23 vutu7akeur y5ghdn5j9k n6fk4nfna4 v9wttpbfk9 n38lu8286q 47vhws6wlr kbd757ywx3 9t245vhmpl a2p9lx4jpn 22mmun2rn5 4468km3ulz 2u9pt9hc89 8s468mfl3y klf5c3l5u5 ppxm28t8ap 424m5254lk uw77j35x4d 578prtvx9j 4dzt52r2t5 e5fvkxwrpn 8c4e2ghe7u zq492l623r 3rd42ekr43 3qcr597p9d; do
  pb "Add :SKAdNetworkItems:$i dict"
  pb "Add :SKAdNetworkItems:$i:SKAdNetworkIdentifier string ${id}.skadnetwork"
  i=$((i+1))
done

# Icona dell'app: un solo PNG 1024x1024 (Xcode 15+).
ICONSET=ios/Runner/Assets.xcassets/AppIcon.appiconset
rm -rf "$ICONSET"; mkdir -p "$ICONSET"
cp ios_config/AppIcon-1024.png "$ICONSET/icon-1024.png"
cat > "$ICONSET/Contents.json" <<'JSON'
{
  "images": [
    { "filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024" }
  ],
  "info": { "author": "xcode", "version": 1 }
}
JSON

# GoogleService-Info.plist nel target Runner + firma automatica con il team Apple.
cp ios_config/GoogleService-Info.plist ios/Runner/GoogleService-Info.plist
gem install xcodeproj --no-document >/dev/null
TEAM_ID="$TEAM_ID" BUNDLE_ID="$BUNDLE_ID" ruby <<'RUBY'
require 'xcodeproj'
require 'fileutils'
proj = Xcodeproj::Project.open('ios/Runner.xcodeproj')
target = proj.targets.find { |t| t.name == 'Runner' }
group = proj.main_group.find_subpath('Runner', true)
ref = group.new_file('GoogleService-Info.plist')
target.add_resources([ref])
target.build_configurations.each do |c|
  c.build_settings['DEVELOPMENT_TEAM'] = ENV['TEAM_ID']
  c.build_settings['CODE_SIGN_STYLE'] = 'Automatic'
end
# App Check (App Attest): il permesso sta nel file .entitlements del target.
File.write('ios/Runner/Runner.entitlements', <<~PLIST)
  <?xml version="1.0" encoding="UTF-8"?>
  <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
  <plist version="1.0">
  <dict>
    <key>com.apple.developer.devicecheck.appattest-environment</key>
    <string>production</string>
  </dict>
  </plist>
PLIST
group.new_file('Runner.entitlements')
target.build_configurations.each { |c| c.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'Runner/Runner.entitlements' }

# Widget iOS (WidgetKit): estensione "NextBusWidget" + App Group condiviso con l'app.
FileUtils.mkdir_p('ios/NextBusWidget')
%w[NextBusWidget.swift LeaderboardWidget.swift WidgetBundle.swift Info.plist NextBusWidget.entitlements].each { |f| FileUtils.cp("ios_config/widget/#{f}", "ios/NextBusWidget/#{f}") }
app_ent = File.read('ios/Runner/Runner.entitlements').sub('</dict>', "  <key>com.apple.security.application-groups</key>\n  <array><string>group.app.lumelabs.bustarragona</string></array>\n</dict>")
File.write('ios/Runner/Runner.entitlements', app_ent)
wt = proj.new_target(:app_extension, 'NextBusWidget', :ios, '15.0')
wg = proj.main_group.new_group('NextBusWidget', 'NextBusWidget')
wt.add_file_references(%w[NextBusWidget.swift LeaderboardWidget.swift WidgetBundle.swift].map { |f| wg.new_file(f) })
wg.new_file('Info.plist'); wg.new_file('NextBusWidget.entitlements')
gen = proj.files.find { |f| f.path.to_s.end_with?('Generated.xcconfig') }
wt.build_configurations.each do |c|
  c.base_configuration_reference = gen if gen
  c.build_settings.merge!(
    'PRODUCT_BUNDLE_IDENTIFIER' => ENV['BUNDLE_ID'] + '.NextBusWidget',
    'INFOPLIST_FILE' => 'NextBusWidget/Info.plist',
    'CODE_SIGN_ENTITLEMENTS' => 'NextBusWidget/NextBusWidget.entitlements',
    'DEVELOPMENT_TEAM' => ENV['TEAM_ID'], 'CODE_SIGN_STYLE' => 'Automatic',
    'SWIFT_VERSION' => '5.0', 'TARGETED_DEVICE_FAMILY' => '1', 'IPHONEOS_DEPLOYMENT_TARGET' => '15.0',
    'MARKETING_VERSION' => '$(FLUTTER_BUILD_NAME)', 'CURRENT_PROJECT_VERSION' => '$(FLUTTER_BUILD_NUMBER)',
    'SKIP_INSTALL' => 'YES', 'LD_RUNPATH_SEARCH_PATHS' => '$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks',
    'PRODUCT_NAME' => '$(TARGET_NAME)', 'ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME' => ''
  )
end
target.add_dependency(wt)
embed = proj.new(Xcodeproj::Project::Object::PBXCopyFilesBuildPhase)
embed.name = 'Embed Foundation Extensions'
embed.symbol_dst_subfolder_spec = :plug_ins
bf = embed.add_file_reference(wt.product_reference)
bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
# prima degli script di Flutter (altrimenti "Cycle inside Runner")
idx = target.build_phases.index { |ph| ph.respond_to?(:shell_script) } || target.build_phases.length
target.build_phases.insert(idx, embed)
proj.save
RUBY
echo "iOS pronto"
