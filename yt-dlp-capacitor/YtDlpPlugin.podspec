Pod::Spec.new do |s|
  s.name = 'YtDlpPlugin'
  s.version = '1.0.0'
  s.summary = 'In-process yt-dlp cache/download bridge for Capacitor iOS'
  s.license = { :type => 'MIT', :file => 'LICENSE' }
  s.homepage = 'https://localhost/'
  s.author = ''
  s.source = { :git => 'https://localhost/', :tag => s.version.to_s }
  s.source_files = 'ios/Plugin/**/*.{swift,h,m,mm}'
  s.ios.deployment_target = '15.0'
  s.dependency 'Capacitor'
  s.frameworks = 'Foundation'
  s.libraries = 'c++'
end
