# frozen_string_literal: true

Gem::Specification.new do |s|
  s.name = "openproject-wecom"
  s.version = "1.0.0"
  s.authors = "OpenProject contributors"
  s.summary = "WeCom organization synchronization and sign-in for OpenProject"
  s.description = s.summary
  s.license = "GPL-3.0-only"
  s.files = Dir["{app,config,db,lib}/**/*"] + %w[README.md]
  s.metadata["rubygems_mfa_required"] = "true"
end
