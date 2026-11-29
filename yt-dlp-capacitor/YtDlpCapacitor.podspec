Pod::Spec.new do |s|
  # Capacitor derives this pod name from the npm package name: yt-dlp-capacitor.
  s.name = 'YtDlpCapacitor'
  s.version = '1.0.1'
  s.summary = 'Embedded Python runtime bridge for the VideoFinder iOS app'
  s.description = 'A Capacitor iOS plugin that embeds Python and runs yt-dlp in-process.'
  s.license = { :type => 'MIT', :file => 'LICENSE' }
  s.homepage = 'https://localhost/'
  s.author = 'VideoFinder'
  s.source = { :git => 'https://localhost/', :tag => s.version.to_s }
  s.source_files = 'ios/Plugin/**/*.{swift,h,m,mm}'
  s.vendored_frameworks = 'Python.xcframework'
  s.ios.deployment_target = '15.0'
  s.swift_version = '5.0'
  s.dependency 'Capacitor'
  s.frameworks = 'Foundation'
  s.libraries = 'c++'
  s.pod_target_xcconfig = {
    'CLANG_CXX_LANGUAGE_STANDARD' => 'c++17',
    'CLANG_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER' => 'NO'
  }
end
