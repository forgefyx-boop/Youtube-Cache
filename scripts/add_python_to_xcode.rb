#!/usr/bin/env ruby
require 'xcodeproj'

root = File.expand_path('..', __dir__)
project_path = File.join(root, 'ios/App/App.xcodeproj')
plugin_path = File.join(root, 'yt-dlp-capacitor')
framework_path = File.join(plugin_path, 'Python.xcframework')
app_packages_path = File.join(plugin_path, 'app')

abort "Missing Xcode project: #{project_path}. Run npx cap add ios first." unless File.directory?(project_path)
abort "Missing #{framework_path}; run scripts/prepare_ytdlp_ios.sh first." unless File.directory?(framework_path)
abort "Missing #{app_packages_path}; run scripts/prepare_ytdlp_ios.sh first." unless File.directory?(app_packages_path)

project = Xcodeproj::Project.open(project_path)
target = project.targets.find { |candidate| candidate.name == 'App' } || project.targets.first
abort 'App target not found in the Xcode project.' unless target

phase_name = 'Process Python libraries'
phase = target.shell_script_build_phases.find { |candidate| candidate.name == phase_name }
phase ||= target.new_shell_script_build_phase(phase_name)
phase.shell_path = '/bin/bash'
phase.shell_script = <<~'SH'
  set -euo pipefail
  PLUGIN_DIR="${PROJECT_DIR}/../../yt-dlp-capacitor"
  PYTHON_XCFRAMEWORK="${PLUGIN_DIR}/Python.xcframework"
  APP_PACKAGES="${PLUGIN_DIR}/app"

  if [ ! -d "$PYTHON_XCFRAMEWORK" ]; then
    echo "error: Missing Python.xcframework. Run scripts/prepare_ytdlp_ios.sh before building."
    exit 1
  fi

  source "$PYTHON_XCFRAMEWORK/build/utils.sh"
  install_python "$PYTHON_XCFRAMEWORK" "$APP_PACKAGES"
SH
phase.show_env_vars_in_log = '0'

# Python's helper script must be able to copy the standard library and app modules.
target.build_configurations.each do |config|
  settings = config.build_settings
  settings['ENABLE_USER_SCRIPT_SANDBOXING'] = 'NO'
  settings['FRAMEWORK_SEARCH_PATHS'] = ['$(inherited)', '$(PROJECT_DIR)']
  settings['HEADER_SEARCH_PATHS'] = ['$(inherited)', '$(BUILT_PRODUCTS_DIR)/Python.framework/Headers']
  settings['CLANG_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER'] = 'NO'
end

# Run after Copy Bundle Resources and before Embed Frameworks.
target.build_phases.delete(phase)
resources_index = target.build_phases.index { |candidate| candidate.is_a?(Xcodeproj::Project::Object::PBXResourcesBuildPhase) }
embed_index = target.build_phases.index do |candidate|
  candidate.is_a?(Xcodeproj::Project::Object::PBXCopyFilesBuildPhase) && candidate.dst_subfolder_spec == '10'
end
insert_at = embed_index || (resources_index ? resources_index + 1 : target.build_phases.length)
target.build_phases.insert(insert_at, phase)

project.save
puts 'Added Python library processing phase to the App target.'
