use strict;
use warnings;

use Test::More;

use FindBin qw($Bin);
use File::Spec;

use PDL;
use PDL::IO::Nifti;
use PDL::IO::BIDS qw(read_bids);


my $file = File::Spec->catfile(
    $Bin,
    'data',
    'test_scaling.nii'
);


# ------------------------------------------------------------
# Create a simple int16 NIfTI
# ------------------------------------------------------------

my $nii = PDL::IO::Nifti->new;

my $data = pdl(
    short,
    [ 10, 20, 30, 40 ]
)->reshape(2, 2);

$nii->img($data);
$nii->write_nii($file);


ok(
    -f $file,
    'NIfTI created'
);


# ------------------------------------------------------------
# Modify scl_slope / scl_inter directly in NIfTI header
#
# NIfTI-1:
#   scl_slope : byte 112, float32
#   scl_inter : byte 116, float32
# ------------------------------------------------------------

open my $fh, '+<:raw', $file
    or die "Cannot open $file: $!";

seek($fh, 112, 0)
    or die "Cannot seek to scl_slope: $!";

print {$fh} pack('f<', 2.0)
    or die "Cannot write scl_slope: $!";

print {$fh} pack('f<', 100.0)
    or die "Cannot write scl_inter: $!";

close $fh
    or die "Cannot close $file: $!";


# ------------------------------------------------------------
# Read
# ------------------------------------------------------------

my $img = read_bids($file);


is_deeply(
    [ $img->dims ],
    [ 2, 2 ],
    'dimensions preserved'
);


# Stored:
#
#   10 20
#   30 40
#
# Expected:
#
#   120 140
#   160 180
#
# if scaling is applied.
#

is(
    $img->at(0, 0),
    120,
    'scaled value 10 -> 120'
);

is(
    $img->at(1, 0),
    140,
    'scaled value 20 -> 140'
);

is(
    $img->at(0, 1),
    160,
    'scaled value 30 -> 160'
);

is(
    $img->at(1, 1),
    180,
    'scaled value 40 -> 180'
);


done_testing;
