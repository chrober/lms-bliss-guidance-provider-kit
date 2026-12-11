use strict;
use warnings;
use FindBin;
use Test::More;

my $host_root = $ENV{BLISS_GUIDANCE_HOST_ROOT};
plan skip_all => 'set BLISS_GUIDANCE_HOST_ROOT to test against a host checkout'
    unless defined $host_root && length $host_root;

unshift @INC, $host_root;
{
    package Slim::Plugin::Base;
    sub initPlugin { return }
    $INC{'Slim/Plugin/Base.pm'} = __FILE__;

    package Slim::Utils::PluginManager;
    sub enabledPlugins { return ('Plugins::LyrionProvider::Plugin') }
    $INC{'Slim/Utils/PluginManager.pm'} = __FILE__;
}
my $root = "$FindBin::Bin/..";
require "$root/templates/LyrionProvider/Provider.pm";
$INC{'Plugins/LyrionProvider/Provider.pm'} = __FILE__;
require "$root/templates/LyrionProvider/Plugin.pm";
require Plugins::BlissGuidance::Discovery;

# Simulate an author having configured a working backend; the template is
# intentionally unavailable until its placeholder backend is replaced.
no warnings qw(redefine once);
local *Plugins::LyrionProvider::Provider::status = sub { return { available => 1, reason => '' } };
my $discovery = Plugins::BlissGuidance::Discovery::discover();
is(scalar @{$discovery->{providers}}, 1, 'host discovers the scaffold provider');
my $provider = $discovery->{providers}->[0];
ok($provider->{available}, 'host accepts the scaffold descriptor')
    or diag($provider->{diagnostic});
is($provider->{descriptor}->{native_spi}->{spi_version}, 3, 'host sees v3');
my $config = eval {
    Plugins::BlissGuidance::Discovery::native_spi_config(
        $provider, { strength => 40, horizon_days => 42 }, {},
    );
};
ok(!$@, 'host accepts scaffold native configuration') or diag($@);
is($config->{options}->{horizon_days}, 42, 'resolved setting reaches the native options');
ok(!exists $config->{selected_channels}, 'host retains ownership of channel selection');

done_testing();
