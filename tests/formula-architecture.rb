#!/usr/bin/env ruby

abort "usage: #{$PROGRAM_NAME} FORMULA [FORMULA ...]" if ARGV.empty?

def selected_macos_url(path, arm:, rosetta:)
  selected_url = nil
  formula_base = Class.new do
    define_singleton_method(:desc) { |*| }
    define_singleton_method(:homepage) { |*| }
    define_singleton_method(:version) { |*| }
    define_singleton_method(:license) { |*| }
    define_singleton_method(:sha256) { |*| }
    define_singleton_method(:on_linux) { |&| }
    define_singleton_method(:test) { |&| }
    define_singleton_method(:url) { |value, **| selected_url = value }
    define_singleton_method(:on_macos) { |&block| class_eval(&block) }
  end

  hardware_mod = Module.new
  cpu_mod = Module.new
  cpu_mod.define_singleton_method(:arm?) { arm }
  cpu_mod.define_singleton_method(:in_rosetta2?) { rosetta }
  hardware_mod.const_set(:CPU, cpu_mod)

  namespace = Module.new
  namespace.const_set(:Formula, formula_base)
  namespace.const_set(:Hardware, hardware_mod)
  namespace.module_eval(File.read(path), path)
  selected_url
end

cases = [
  ["native Apple Silicon selects darwin-arm64", true, false, "lpm-darwin-arm64.zip"],
  ["Rosetta on Apple Silicon selects darwin-arm64", false, true, "lpm-darwin-arm64.zip"],
  ["native Intel Mac selects darwin-x64", false, false, "lpm-darwin-x64.zip"],
]

ARGV.each do |path|
  cases.each do |name, arm, rosetta, expected_suffix|
    actual = selected_macos_url(path, arm:, rosetta:)
    unless actual&.end_with?(expected_suffix)
      abort "FAIL: #{File.basename(path)}: #{name} (expected *#{expected_suffix}, got #{actual.inspect})"
    end
    puts "PASS: #{File.basename(path)}: #{name}"
  end
end
