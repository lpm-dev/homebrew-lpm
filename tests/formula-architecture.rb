#!/usr/bin/env ruby

abort "usage: #{$PROGRAM_NAME} FORMULA [FORMULA ...]" if ARGV.empty?

def evaluate_macos_formula(path, arm:, rosetta:)
  selected_url = nil
  selected_sha256 = nil
  formula_base = Class.new do
    define_singleton_method(:desc) { |*| }
    define_singleton_method(:homepage) { |*| }
    define_singleton_method(:version) { |*| }
    define_singleton_method(:license) { |*| }
    define_singleton_method(:depends_on) { |*, **| }
    define_singleton_method(:on_linux) { |&_block| }
    define_singleton_method(:test) { |&_block| }
    define_singleton_method(:url) { |value, **_kwargs| selected_url = value }
    define_singleton_method(:sha256) { |value| selected_sha256 = value }
    define_singleton_method(:on_macos) { |&block| class_eval(&block) }
  end

  os_mod = Module.new
  os_mod.define_singleton_method(:mac?) { true }

  hardware_mod = Module.new
  cpu_mod = Module.new
  cpu_mod.define_singleton_method(:arm?) { arm }
  cpu_mod.define_singleton_method(:in_rosetta2?) { rosetta }
  hardware_mod.const_set(:CPU, cpu_mod)

  namespace = Module.new
  namespace.const_set(:Formula, formula_base)
  namespace.const_set(:OS, os_mod)
  namespace.const_set(:Hardware, hardware_mod)
  namespace.module_eval(File.read(path), path)
  formula_class = namespace.const_get(:Lpm)
  caveats = formula_class.instance_methods.include?(:caveats) ? formula_class.new.caveats : nil
  { url: selected_url, sha256: selected_sha256, caveats: caveats }
end

ARGV.each do |path|
  arm_result = evaluate_macos_formula(path, arm: true, rosetta: false)
  rosetta_result = evaluate_macos_formula(path, arm: false, rosetta: true)
  intel_result = evaluate_macos_formula(path, arm: false, rosetta: false)

  unless arm_result[:url]&.end_with?("lpm-darwin-arm64.zip")
    abort "FAIL: #{File.basename(path)}: native Apple Silicon must select lpm-darwin-arm64.zip (got #{arm_result[:url].inspect})"
  end
  unless arm_result[:sha256]&.match?(/\A[0-9a-f]{64}\z/)
    abort "FAIL: #{File.basename(path)}: native Apple Silicon must declare a SHA-256"
  end
  unless arm_result[:caveats].nil?
    abort "FAIL: #{File.basename(path)}: native Apple Silicon must not emit Rosetta caveats"
  end
  puts "PASS: #{File.basename(path)}: native Apple Silicon selects darwin-arm64 with no Rosetta caveat"

  unless rosetta_result[:url]&.end_with?("lpm-darwin-x64.zip")
    abort "FAIL: #{File.basename(path)}: Rosetta Homebrew must keep lpm-darwin-x64.zip (got #{rosetta_result[:url].inspect})"
  end
  unless rosetta_result[:sha256] == intel_result[:sha256] && rosetta_result[:sha256] != arm_result[:sha256]
    abort "FAIL: #{File.basename(path)}: Rosetta Homebrew must pair lpm-darwin-x64.zip with the x64 SHA-256"
  end
  unless rosetta_result[:caveats]&.include?("Rosetta 2") && rosetta_result[:caveats]&.include?("/opt/homebrew")
    abort "FAIL: #{File.basename(path)}: Rosetta Homebrew must warn and recommend /opt/homebrew (got #{rosetta_result[:caveats].inspect})"
  end
  puts "PASS: #{File.basename(path)}: Rosetta Homebrew keeps darwin-x64 and warns to switch to /opt/homebrew"

  unless intel_result[:url]&.end_with?("lpm-darwin-x64.zip")
    abort "FAIL: #{File.basename(path)}: native Intel Mac must select lpm-darwin-x64.zip (got #{intel_result[:url].inspect})"
  end
  unless intel_result[:sha256]&.match?(/\A[0-9a-f]{64}\z/) && intel_result[:sha256] != arm_result[:sha256]
    abort "FAIL: #{File.basename(path)}: native Intel Mac must pair lpm-darwin-x64.zip with the x64 SHA-256"
  end
  unless intel_result[:caveats].nil?
    abort "FAIL: #{File.basename(path)}: native Intel Mac must not emit Rosetta caveats"
  end
  puts "PASS: #{File.basename(path)}: native Intel Mac selects darwin-x64 with no Rosetta caveat"
end
