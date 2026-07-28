use strict;
use warnings;

use Test::More;

sub dies_ok {
    my ($code, $name) = @_;

    my $ok = eval {
        $code->();
        1;
    };

    my $error = $@;

    ok(
        !$ok && length($error),
        $name
    );
}

use FindBin qw($Bin);
use File::Spec;

use PDL;
use PDL::IO::Nifti;
use PDL::IO::BIDS qw(
    read_bids
    voxel_value
);


my $file = File::Spec->catfile(
    $Bin,
    'data',
    'test_voxel_value.nii'
);


# ============================================================
# Create test image
#
# Dimensions:
#
#     10 x 20 x 30
#
# sequence() gives a unique value to every voxel.
#
# For PDL dimensions (10,20,30):
#
#     value(i,j,k) = i + 10*j + 200*k
#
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
# Basic voxel access
# ============================================================

is(
    voxel_value($img, 0, 0, 0),
    0,
    'voxel (0,0,0) = 0'
);

is(
    voxel_value($img, 1, 0, 0),
    1,
    'voxel (1,0,0) = 1'
);

is(
    voxel_value($img, 0, 1, 0),
    10,
    'voxel (0,1,0) = 10'
);

is(
    voxel_value($img, 0, 0, 1),
    200,
    'voxel (0,0,1) = 200'
);


# ============================================================
# Arbitrary voxel
#
# (3,4,5):
#
#     3 + 10*4 + 200*5
#   = 1043
# ============================================================

is(
    voxel_value($img, 3, 4, 5),
    1043,
    'voxel (3,4,5) = 1043'
);


# ============================================================
# Upper valid voxel
#
# Dimensions are 10 x 20 x 30, so:
#
#     (9,19,29)
#
# is the last valid voxel.
#
# value = 9 + 10*19 + 200*29
#       = 5999
# ============================================================

is(
    voxel_value($img, 9, 19, 29),
    5999,
    'last voxel = 5999'
);


# ============================================================
# Integer requirement
# ============================================================

dies_ok(
    sub {
        voxel_value($img, 1.5, 2, 3);
    },
    'fractional X index is rejected'
);

dies_ok(
    sub {
        voxel_value($img, 1, 2.5, 3);
    },
    'fractional Y index is rejected'
);

dies_ok(
    sub {
        voxel_value($img, 1, 2, 3.5);
    },
    'fractional Z index is rejected'
);


# ============================================================
# Bounds checking
# ============================================================

dies_ok(
    sub {
        voxel_value($img, -1, 0, 0);
    },
    'negative X is rejected'
);

dies_ok(
    sub {
        voxel_value($img, 10, 0, 0);
    },
    'X == dim[0] is rejected'
);

dies_ok(
    sub {
        voxel_value($img, 0, 20, 0);
    },
    'Y == dim[1] is rejected'
);

dies_ok(
    sub {
        voxel_value($img, 0, 0, 30);
    },
    'Z == dim[2] is rejected'
);


# ============================================================
# Negative out-of-bounds
# ============================================================

dies_ok(
    sub {
        voxel_value($img, 0, -1, 0);
    },
    'negative Y is rejected'
);

dies_ok(
    sub {
        voxel_value($img, 0, 0, -1);
    },
    'negative Z is rejected'
);


done_testing;
