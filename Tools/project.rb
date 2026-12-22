require 'xcodeproj'
p = Xcodeproj::Project.new('Folio.xcodeproj')
t = p.new_target(:application, 'Folio', :ios, '18.0')
files = p.main_group.new_group('Folio', 'Folio')
Dir['Folio/*'].sort.each do |path|
  f = files.new_file(File.basename(path))
  t.source_build_phase.add_file_reference(f) if path.end_with?('.swift')
  t.resources_build_phase.add_file_reference(f) if path.end_with?('.xcassets')
end
t.frameworks_build_phase.clear
proof = p.main_group.new_file("Proofreading/FolioProof.xcframework")
t.frameworks_build_phase.add_file_reference(proof)
notices = p.main_group.new_file("Proofreading/Notices.txt")
t.resources_build_phase.add_file_reference(notices)
t.build_configurations.each do |config|
  s = config.build_settings
  s.merge!({
    'SDKROOT'=>'auto','SUPPORTED_PLATFORMS'=>'iphoneos iphonesimulator macosx',
    'MACOSX_DEPLOYMENT_TARGET'=>'15.0', 'IPHONEOS_DEPLOYMENT_TARGET'=>'18.0',
    'TARGETED_DEVICE_FAMILY'=>'1,2','SUPPORTS_MACCATALYST'=>'NO',
    'INFOPLIST_FILE'=>'Folio/Info.plist','GENERATE_INFOPLIST_FILE'=>'YES',
    'INFOPLIST_KEY_UIApplicationSceneManifest_Generation[sdk=iphone*]'=>'YES',
    'INFOPLIST_KEY_UILaunchScreen_Generation[sdk=iphone*]'=>'YES',
    'INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad'=>'UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight',
    'INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone'=>'UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight',
    'SWIFT_VERSION'=>'5.0','PRODUCT_BUNDLE_IDENTIFIER'=>'in.paulbout.Folio',
    'PRODUCT_NAME'=>'Folio','MARKETING_VERSION'=>'1.0','CURRENT_PROJECT_VERSION'=>'1',
    'ASSETCATALOG_COMPILER_APPICON_NAME'=>'AppIcon',
    'CODE_SIGN_STYLE'=>'Automatic','CODE_SIGN_IDENTITY[sdk=macosx*]'=>'-',
    'LD_RUNPATH_SEARCH_PATHS'=>'$(inherited) @executable_path/Frameworks @executable_path/../Frameworks'
  })
  s.delete('CODE_SIGN_IDENTITY[sdk=iphoneos*]')
end
dep = p.new(Xcodeproj::Project::Object::XCRemoteSwiftPackageReference)
dep.repositoryURL='https://github.com/swiftlang/swift-markdown.git'
dep.requirement={'kind'=>'exactVersion','version'=>'0.9.0'}
p.root_object.package_references << dep
product=p.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
product.package=dep
product.product_name='Markdown'
t.package_product_dependencies << product
link=p.new(Xcodeproj::Project::Object::PBXBuildFile)
link.product_ref=product
t.frameworks_build_phase.files << link
p.save
scheme = Xcodeproj::XCScheme.new
scheme.configure_with_targets(t,nil)
scheme.save_as(p.path,'Folio',true)

# Keep simulator UI checks in their own scheme so My Mac builds only the app.
ui = p.new_target(:ui_test_bundle, 'FolioUITests', :ios, '18.0')
ui.add_dependency(t)
files = p.main_group.new_group('UITests', 'UITests')
ui.source_build_phase.add_file_reference(files.new_file('FolioUITests.swift'))
ui.frameworks_build_phase.clear
ui.build_configurations.each do |config|
  config.build_settings.merge!({
    'PRODUCT_BUNDLE_IDENTIFIER'=>'in.paulbout.FolioUITests',
    'GENERATE_INFOPLIST_FILE'=>'YES', 'TEST_TARGET_NAME'=>'Folio',
    'TARGETED_DEVICE_FAMILY'=>'1,2', 'SWIFT_VERSION'=>'5.0',
    'CODE_SIGN_STYLE'=>'Automatic'
  })
end
p.save
test_scheme = Xcodeproj::XCScheme.new
test_scheme.configure_with_targets(t, ui)
test_scheme.save_as(p.path, 'FolioUITests', true)
