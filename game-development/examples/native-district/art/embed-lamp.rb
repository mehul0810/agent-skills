#!/usr/bin/env ruby
# Embed the exact Blender OBJ into a source file for the standalone binary.
abort 'usage: embed-lamp.rb input.obj output.swift' unless ARGV.length == 2
obj = File.read(ARGV[0])
abort 'unexpected Swift delimiter' if obj.include?('"""')
File.write(ARGV[1], "// Generated from art/district_lamp.obj by art/embed-lamp.rb. Do not edit.\nlet districtLampOBJ = \"\"\"\n#{obj}\"\"\"\n")
