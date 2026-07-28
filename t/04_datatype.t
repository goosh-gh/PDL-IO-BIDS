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
    'test_datatype.nii'
);


# ------------------------------------------------------------
# Float32
# ------------------------------------------------------------

my $nii = PDL::IO::Nifti->new;

my $original = pdl(
    float,
    [
        1.25, 2.5,
        3.75, 4.125,
    ]
)->reshape(2, 2);

is_deeply(
    [ $original->dims ],
    [ 2, 2 ],
    'test data are 2 x 2'
);

$nii->img($original);
$nii->write_nii($file);


my $img = read_bids($file);

is_deeply(
    [ $img->dims ],
    [ 2, 2 ],
    'float32 dimensions'
);

ok(
    abs($img->at(0,0) - 1.25) < 1e-6,
    'float32 value 1'
);

ok(
    abs($img->at(1,1) - 4.125) < 1e-6,
    'float32 value 2'
);


# ------------------------------------------------------------
# Integer values
# ------------------------------------------------------------

$nii = PDL::IO::Nifti->new;

my $integer = pdl(
    short,
    [
        10, -20,
        300, -400,
    ]
)->reshape(2, 2);

$nii->img($integer);
$nii->write_nii($file);


$img = read_bids($file);

is_deeply(
    [ $img->dims ],
    [ 2, 2 ],
    'integer dimensions'
);

is(
    $img->at(0,0),
    10,
    'integer value 1'
);

is(
    $img->at(1,1),
    -400,
    'integer value 2'
);


done_testing;
