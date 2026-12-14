Pod::Spec.new do |spec|
  spec.name = 'WelcomeKit'
  spec.version = '0.1.0'
  spec.summary = 'Configurable UIKit onboarding with pages, media, and switch options.'
  spec.description = <<-DESC
    WelcomeKit presents a sequence of pages with media, text, and switch options, preserves pending
    choices, and returns one outcome to the host app. The host owns persistence,
    dismissal, and any work triggered by those choices.
  DESC
  spec.homepage = 'https://github.com/TimOliver/WelcomeKit'
  spec.license = { :type => 'MIT', :file => 'LICENSE' }
  spec.author = 'Tim Oliver'
  spec.source = { :git => 'https://github.com/TimOliver/WelcomeKit.git', :tag => spec.version.to_s }
  spec.ios.deployment_target = '15.0'
  spec.swift_versions = ['5.0']
  spec.source_files = 'Sources/**/*.swift'
  spec.resource_bundles = {
    'WelcomeKitResources' => 'Sources/Resources/**/*.strings'
  }
  spec.frameworks = 'UIKit'
  spec.dependency 'BlurUIKit', '~> 1.7'
  spec.dependency 'TORoundedButton', '~> 2.1'

  spec.test_spec 'Localization' do |tests|
    tests.source_files = 'Tests/WelcomeStringsTests.swift'
  end
end
