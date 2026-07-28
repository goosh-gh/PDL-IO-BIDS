use strict;
use warnings;

use Test::More;

use FindBin qw($Bin);
use File::Spec;

use PDL;
use PDL::IO::Nifti;
use PDL::IO::BIDS qw(
    read_bids
    voxel_in_bounds
);


my $file = File::Spec->catfile(
    $Bin,
    'data',
    'test_bounds.nii'
);


# ============================================================
# Create 3D test image
#
# Dimensions:
#
#     10 x 20 x 30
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
# Exact integer coordinates
# ============================================================

ok(
    voxel_in_bounds($img, 0, 0, 0),
    '(0,0,0) is inside'
);

ok(
    voxel_in_bounds($img, 9, 19, 29),
    '(9,19,29) is inside'
);


# ============================================================
# Continuous coordinates
#
# These are valid because the coordinate is still inside
# the half-open voxel index range.
# ============================================================

ok(
    voxel_in_bounds($img, 0.1, 0.2, 0.3),
    'positive fractional coordinate is inside'
);

ok(
    voxel_in_bounds($img, 9.9, 19.9, 29.9),
    'fractional coordinate near upper boundary is inside'
);


# ============================================================
# Outside: negative coordinates
# ============================================================

ok(
    !voxel_in_bounds($img, -0.001, 10, 10),
    'negative X is outside'
);

ok(
    !voxel_in_bounds($img, 10, -0.001, 10),
    'negative Y is outside'
);

ok(
    !voxel_in_bounds($img, 10, 10, -0.001),
    'negative Z is outside'
);


# ============================================================
# Outside: upper boundary
#
# For dimensions 10 x 20 x 30:
#
#     x = 10 is outside
#     y = 20 is outside
#     z = 30 is outside
# ============================================================

ok(
    !voxel_in_bounds($img, 10, 10, 10),
    'X = dim[0] is outside'
);

ok(
    !voxel_in_bounds($img, 5, 20, 10),
    'Y = dim[1] is outside'
);

ok(
    !voxel_in_bounds($img, 5, 10, 30),
    'Z = dim[2] is outside'
);


# ============================================================
# Just inside / just outside
# ============================================================

ok(
    voxel_in_bounds($img, 9.999999, 19.999999, 29.999999),
    'just inside upper boundary'
);

ok(
    !voxel_in_bounds($img, 10.000001, 19.999999, 29.999999),
    'just outside X upper boundary'
);

ok(
    !voxel_in_bounds($img, 9.999999, 20.000001, 29.999999),
    'just outside Y upper boundary'
);

ok(
    !voxel_in_bounds($img, 9.999999, 19.999999, 30.000001),
    'just outside Z upper boundary'
);


done_testing;
