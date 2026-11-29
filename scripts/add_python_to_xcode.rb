#!/usr/bin/env ruby
require 'xcodeproj'
root = File.expand_path('..', __dir__)
project_path = File.join(root, 'ios/App/App.xcodeproj')
folder_path = File.join(root, 'ios/App/App/PythonRuntime')
abort "Missing #{folder_path}; run scripts/prepare_ytdlp_ios.sh first" unless Dir.exist?(folder_path)
project = Xcodeproj::Project.open(project_path)
target = project.targets.find { |t| t.name == 'App' } || project.targets.first
abort 'App target not found' unless target
existing = project.files.find { |f| f.path == 'PythonRuntime' && f.last_known_file_type == 'folder' }
file = existing
unless file
  file = project.new_file('PythonRuntime')
  file.source_tree = '<group>'
  file.last_known_file_type = 'folder'
  target.add_file_references([file])
end
unless target.resources_build_phase.files_references.include?(file)
  target.add_resources([file])
end
project.save
puts 'Added PythonRuntime folder reference to Xcode target'
