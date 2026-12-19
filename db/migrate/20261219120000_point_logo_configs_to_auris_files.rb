# The logo files kept their names when the artwork changed, so CDNs and browsers
# holding the year-long cached copy kept showing the old one. New file names
# bust those caches; only installs still on the default paths are moved.
class PointLogoConfigsToAurisFiles < ActiveRecord::Migration[7.1]
  PATHS = {
    'LOGO' => ['/brand-assets/logo.svg', '/brand-assets/logo_auris.svg'],
    'LOGO_DARK' => ['/brand-assets/logo_dark.svg', '/brand-assets/logo_auris_dark.svg']
  }.freeze

  def up
    PATHS.each do |name, (old_path, new_path)|
      config = InstallationConfig.find_by(name: name)
      next unless config&.value == old_path

      config.update!(value: new_path)
    end
  end

  def down; end
end
