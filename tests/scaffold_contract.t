use strict;
use warnings;
use FindBin;
use JSON::PP qw(decode_json);
use Test::More;

my $root = "$FindBin::Bin/..";
my $descriptor_path = "$root/fixtures/provider-descriptor-v1-all-controls.json";
open my $descriptor_fh, '<', $descriptor_path or die "cannot read $descriptor_path: $!";
my $descriptor = decode_json(do { local $/; <$descriptor_fh> });
close $descriptor_fh;

is($descriptor->{protocol_version}, 1, 'fixture declares descriptor protocol v1');
is($descriptor->{provider_id}, 'example-guidance', 'fixture has stable provider identity');
is($descriptor->{settings_uri}, 'plugins/ExampleGuidance/settings/exampleguidance.html', 'fixture declares a provider-owned settings page');
ok(ref($descriptor->{controls}) eq 'ARRAY' && @{$descriptor->{controls}} == 4, 'fixture covers all canonical control kinds');

my %controls = map { $_->{key} => $_ } @{$descriptor->{controls}};
is($controls{enabled_by_default}->{type}, 'boolean', 'boolean setting is described without markup');
is($controls{strategy}->{type}, 'enum', 'enum setting is described without markup');
is($controls{strength}->{render_as}, 'slider', 'slider widget is descriptor-owned');
is($controls{horizon_days}->{render_as}, 'number', 'number widget is descriptor-owned');
ok(!exists $controls{strength}->{html}, 'descriptor never contains raw markup');
is($descriptor->{native_spi}->{spi_version}, 3, 'fixture declares native SPI v3');
is($descriptor->{native_spi}->{protocol}, 'bliss-guidance-jsonl-v3', 'fixture names the v3 protocol');
is($controls{strength}->{guidance_channel}, 'example_signal', 'host can bind the strength control to its channel');

{
    package Slim::Plugin::Base;
    sub initPlugin { return }
    $INC{'Slim/Plugin/Base.pm'} = __FILE__;
}
require "$root/templates/LyrionProvider/Provider.pm";
$INC{'Plugins/LyrionProvider/Provider.pm'} = __FILE__;
require "$root/templates/LyrionProvider/Plugin.pm";
my $scaffold_descriptor = Plugins::LyrionProvider::Plugin->guidance_provider_descriptor_v1();
is($scaffold_descriptor->{native_spi}->{spi_version}, 3, 'scaffold advertises the same v3 protocol');
is($scaffold_descriptor->{presentation}{channel_labels}{example_signal}, 'EXAMPLE_GUIDANCE_SIGNAL',
    'scaffold declares a provider-owned channel label');
is($scaffold_descriptor->{presentation}{explanations}{'example.observed'}, 'EXAMPLE_GUIDANCE_OBSERVED',
    'scaffold declares a provider-owned explanation');
my $scaffold_status = Plugins::LyrionProvider::Plugin->guidance_provider_status_v1();
ok(!$scaffold_status->{available}, 'unconfigured scaffold is not advertised as usable');
like($scaffold_status->{reason}, qr/configur/i, 'unconfigured status explains what is needed');
my $config = eval { Plugins::LyrionProvider::Plugin->guidance_provider_native_spi_config_v1({horizon_days=>42, strength=>70}, {}) };
ok(!$@, 'the native factory accepts the host method-call convention') or diag($@);
is($config->{spi_version}, 3, 'native configuration identifies v3');
is($config->{options}->{horizon_days}, 42, 'factory receives directly resolved host settings');
ok(!exists $config->{selected_channels}, 'provider does not determine host channel choices');

for my $relative (
    'templates/LyrionProvider/Plugin.pm',
    'templates/LyrionProvider/Provider.pm',
    'templates/LyrionProvider/Settings.pm',
    'templates/LyrionProvider/strings.txt',
    'templates/LyrionProvider/HTML/EN/plugins/LyrionProvider/settings/provider.html',
) {
    ok(-f "$root/$relative", "template exists: $relative");
}

open my $template_fh, '<', "$root/templates/LyrionProvider/HTML/EN/plugins/LyrionProvider/settings/provider.html"
    or die "cannot read provider settings template: $!";
my $template = do { local $/; <$template_fh> };
close $template_fh;
like($template, qr/settings\/footer\.html/, 'provider settings template includes the standard explicit Save footer');

done_testing();
