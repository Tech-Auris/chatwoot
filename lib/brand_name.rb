# The product name shown to people (charges, proposals, PDFs, admin pages).
# Read from Super Admin › INSTALLATION_NAME, so renaming the product needs no deploy.
module BrandName
  DEFAULT = 'Auris'.freeze

  def self.current
    GlobalConfig.get('INSTALLATION_NAME')['INSTALLATION_NAME'].presence || DEFAULT
  end
end
