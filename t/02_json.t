use strict;
use warnings;

use Test::More;

use FindBin qw($Bin);
use File::Spec;

use PDL;
use PDL::IO::Nifti;
use PDL::IO::BIDS qw(read_bids);


my $nii_file = File::Spec->catfile(
    $Bin,
    'data',
    'test_T1w.nii'
);

my $json_file = File::Spec->catfile(
    $Bin,
    'data',
    'test_T1w.json'
);


# ------------------------------------------------------------
# Create NIfTI
# ------------------------------------------------------------

my $nii = PDL::IO::Nifti->new;

$nii->img(
    zeros(float, 4, 5, 6)
);

$nii->write_nii($nii_file);


# ------------------------------------------------------------
# Create BIDS JSON
# ------------------------------------------------------------

open my $fh, '>:encoding(UTF-8)', $json_file
    or die "Cannot create $json_file: $!";

print {$fh} <<'JSON';
{
    "Modality": "MR",
    "MagneticFieldStrength": 3,
    "RepetitionTime": 2.0,
    "EchoTime": 0.003
}
JSON

close $fh;


# ------------------------------------------------------------
# Read
# ------------------------------------------------------------

my $img = read_bids($nii_file);


is(
    $img->hdr->{_bids}->{Modality},
    'MR',
    'Modality'
);

is(
    $img->hdr->{_bids}->{MagneticFieldStrength},
    3,
    'MagneticFieldStrength'
);

is(
    $img->hdr->{_bids}->{RepetitionTime},
    2.0,
    'RepetitionTime'
);

is(
    $img->hdr->{_bids}->{EchoTime},
    0.003,
    'EchoTime'
);


ok(
    -f $img->hdr->{_bids_json},
    'BIDS JSON path is stored'
);


done_testing;
