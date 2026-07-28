use strict;
use warnings;

use Test::More;

use FindBin qw($Bin);
use File::Spec;

use PDL;
use PDL::IO::Nifti;
use PDL::IO::BIDS qw(
    read_bids
    voxel_index
);


my $file = File::Spec->catfile(
    $Bin,
    'data',
    'test_voxel_index.nii'
);


# ============================================================
# Create test image
# ============================================================

my $nii = PDL::IO::Nifti->new;

my $data = sequence(
    float,
    10, 20, 30
);

$nii->img($data);
$nii->write_nii($file);


my $img = read_bids($file);


# ============================================================
# Exact integers
# ============================================================

my $v = voxel_index(
    $img,
    10, 20, 30
);

is_deeply(
    [ $v->dims ],
    [ 3 ],
    'voxel index is 3-element PDL'
);

is(
    $v->at(0),
    10,
    'integer X unchanged'
);

is(
    $v->at(1),
    20,
    'integer Y unchanged'
);

is(
    $v->at(2),
    30,
    'integer Z unchanged'
);


# ============================================================
# Fractional coordinates
# ============================================================

$v = voxel_index(
    $img,
    10.2, 20.7, 30.4
);

is(
    $v->at(0),
    10,
    '10.2 -> 10'
);

is(
    $v->at(1),
    21,
    '20.7 -> 21'
);

is(
    $v->at(2),
    30,
    '30.4 -> 30'
);


# ============================================================
# Halfway points
#
# nearest integer:
#
#     10.5 -> 11
#     20.5 -> 21
#     30.5 -> 31
# ============================================================

$v = voxel_index(
    $img,
    10.5, 20.5, 30.5
);

is(
    $v->at(0),
    11,
    '10.5 -> 11'
);

is(
    $v->at(1),
    21,
    '20.5 -> 21'
);

is(
    $v->at(2),
    31,
    '30.5 -> 31'
);


# ============================================================
# Values just below halfway
# ============================================================

$v = voxel_index(
    $img,
    10.499, 20.499, 30.499
);

is(
    $v->at(0),
    10,
    '10.499 -> 10'
);

is(
    $v->at(1),
    20,
    '20.499 -> 20'
);

is(
    $v->at(2),
    30,
    '30.499 -> 30'
);


# ============================================================
# Negative coordinates
#
# voxel_index() deliberately does NOT perform bounds checking.
#
# This is intentional:
#
#     -0.4 -> 0
#     -0.6 -> 0 with the current nearest-integer convention
#
# We mainly verify that conversion itself works.
# ============================================================

$v = voxel_index(
    $img,
    -0.4, -1.4, -2.4
);

is(
    $v->at(0),
    0,
    '-0.4 -> 0'
);

is(
    $v->at(1),
    -1,
    '-1.4 -> -1'
);

is(
    $v->at(2),
    -2,
    '-2.4 -> -2'
);



# ============================================================
# Negative coordinates: exact half-integers
# ============================================================

$v = voxel_index(
    $img,
    -0.5, -1.5, -2.5
);

is(
    $v->at(0),
    -1,
    '-0.5 -> -1'
);

is(
    $v->at(1),
    -2,
    '-1.5 -> -2'
);

is(
    $v->at(2),
    -3,
    '-2.5 -> -3'
);


done_testing;
