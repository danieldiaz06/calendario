# Añade al proyecto de Xcode la extensión del widget (CalendarioWidget) y la incrusta en Runner.
# Se ejecuta en GitHub Actions antes de compilar (no hace falta Xcode en Windows).
require 'xcodeproj'

ruta = File.join(__dir__, 'Runner.xcodeproj')
proyecto = Xcodeproj::Project.open(ruta)
if proyecto.targets.any? { |t| t.name == 'CalendarioWidget' }
  puts 'El widget ya estaba en el proyecto.'
  exit 0
end

runner = proyecto.targets.find { |t| t.name == 'Runner' }
widget = proyecto.new_target(:app_extension, 'CalendarioWidget', :ios, '17.0', nil, :swift)
widget.add_build_configuration('Profile', :release) unless widget.build_configurations.any? { |c| c.name == 'Profile' }

grupo = proyecto.main_group.new_group('CalendarioWidget', 'CalendarioWidget')
widget.add_file_references([grupo.new_reference('CalendarioWidget.swift')])
grupo.new_reference('Info.plist')
grupo.new_reference('CalendarioWidget.entitlements')

widget.build_configurations.each do |c|
  s = c.build_settings
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.misapps.calendario.CalendarioWidget'
  s['INFOPLIST_FILE'] = 'CalendarioWidget/Info.plist'
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['SWIFT_VERSION'] = '5.0'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['SKIP_INSTALL'] = 'YES'
  s['MARKETING_VERSION'] = '1.0'
  s['CURRENT_PROJECT_VERSION'] = '1'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
  s['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
end

runner.add_dependency(widget)
incrustar = runner.new_copy_files_build_phase('Embed Foundation Extensions')
incrustar.symbol_dst_subfolder_spec = :plug_ins
archivo = incrustar.add_file_reference(widget.product_reference, true)
archivo.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }

# Debe ir antes del script "Thin Binary" de Flutter o Xcode detecta un ciclo.
fases = runner.build_phases
delgado = fases.find { |f| f.respond_to?(:name) && f.name.to_s.include?('Thin Binary') }
if delgado
  fases.delete(incrustar)
  fases.insert(fases.index(delgado), incrustar)
end

proyecto.save
puts 'Widget añadido al proyecto.'
