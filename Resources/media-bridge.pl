#!/usr/bin/perl
# Loads libNIMediaBridge.dylib inside Apple-signed /usr/bin/perl, which MediaRemote still answers on macOS 15.4+.
# Usage: media-bridge.pl /path/to/libNIMediaBridge.dylib stream|send
use strict;
use warnings;
use DynaLoader;

my ($lib, $fn) = @ARGV;
die "usage: media-bridge.pl LIB stream|send\n" unless defined $lib && defined $fn && $fn =~ /^(stream|send)$/;

my $handle = DynaLoader::dl_load_file($lib, 0) or die "load failed: " . DynaLoader::dl_error() . "\n";
my $symbol = DynaLoader::dl_find_symbol($handle, "ni_$fn") or die "symbol missing: " . DynaLoader::dl_error() . "\n";
my $xsub = DynaLoader::dl_install_xsub("main::ni_$fn", $symbol);
&$xsub();
