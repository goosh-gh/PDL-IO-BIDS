use strict;
use warnings;

use Test::More;

use FindBin qw($Bin);
use File::Spec;

use PDL;
use PDL::IO::BIDS qw(
    read_bids
    voxel_value_at
    voxel_to_world
    world_to_voxel
    value_at_world_linear
);


# ============================================================
# Create a minimal 3D NIfTI.
#
# Dimensions:
#
#     5 x 6 x 7
#
# Voxel value:
#
#     f(i,j,k) = i + 10*j + 100*k
#
# This is a linear function in all three dimensions.
#
# Therefore trilinear interpolation should reproduce the
# exact analytical value at arbitrary continuous coordinates.
#
# ============================================================

my $file = File::Spec->catfile(
    $Bin,
    'data',
    'test_trilinear.nii'
);


my $header = "\0" x 348;


# ------------------------------------------------------------
# sizeof_hdr
# ------------------------------------------------------------

substr($header, 0, 4) =
    pack('V', 348);


# ------------------------------------------------------------
# Dimensions
# ------------------------------------------------------------

my @dim = (
    3,
    5,
    6,
    7,
    1,
    1,
    1,
    1,
);

substr($header, 40, 16) =
    pack('s<8', @dim);


# ------------------------------------------------------------
# datatype = FLOAT32
# ------------------------------------------------------------

substr($header, 70, 2) =
    pack('s<', 16);

substr($header, 72, 2) =
    pack('s<', 32);


# ------------------------------------------------------------
# voxel size
# ------------------------------------------------------------

my @pixdim = (
    0,
    2,
    3,
    4,
    1,
    1,
    1,
    1,
);

substr($header, 76, 32) =
    pack('f<8', @pixdim);


# ------------------------------------------------------------
# vox_offset
# ------------------------------------------------------------

substr($header, 108, 4) =
    pack('f<', 352);


# ------------------------------------------------------------
# no scaling
# ------------------------------------------------------------

substr($header, 112, 4) =
    pack('f<', 0);

substr($header, 116, 4) =
    pack('f<', 0);


# ------------------------------------------------------------
# sform
#
# X = 2*i + 100
# Y = 3*j + 200
# Z = 4*k + 300
# ------------------------------------------------------------

substr($header, 254, 2) =
    pack('s<', 1);


substr($header, 280, 16) =
    pack(
        'f<4',
        2, 0, 0, 100
    );

substr($header, 296, 16) =
    pack(
        'f<4',
        0, 3, 0, 200
    );

substr($header, 312, 16) =
    pack(
        'f<4',
        0, 0, 4, 300
    );


# ------------------------------------------------------------
# magic
# ------------------------------------------------------------

substr($header, 344, 4) =
    "n+1\0";


# ------------------------------------------------------------
# Generate image data.
#
# f(i,j,k) = i + 10*j + 100*k
# ------------------------------------------------------------

my @values;

for my $k (0 .. 6) {
    for my $j (0 .. 5) {
        for my $i (0 .. 4) {

            push @values,
                $i + 10 * $j + 100 * $k;
        }
    }
}


# ------------------------------------------------------------
# Write file.
# ------------------------------------------------------------

open my $fh, '>:raw', $file
    or die "Cannot create $file: $!";

print {$fh} $header;

print {$fh} "\0\0\0\0";

print {$fh} pack('f<*', @values);

close $fh
    or die "Cannot close $file: $!";


# ============================================================
# Read image.
# ============================================================

my $img = read_bids($file);


is_deeply(
    [ $img->dims ],
    [ 5, 6, 7 ],
    '3D dimensions'
);


# ============================================================
# Test 1:
#
# Exact voxel center.
#
# (1,2,3)
#
# value = 1 + 20 + 300 = 321
# ============================================================

is(
    value_at_world_linear(
        $img,
        102,
        206,
        312
    ),
    321,
    'exact voxel coordinate'
);


# ============================================================
# Test 2:
#
# X interpolation only.
#
# voxel = (1.5, 2, 3)
#
# value = 1.5 + 20 + 300
#       = 321.5
# ============================================================

my $world_x = voxel_to_world(
    $img,
    1.5, 2, 3
);

cmp_ok(
    abs(
        value_at_world_linear(
            $img,
            $world_x->at(0),
            $world_x->at(1),
            $world_x->at(2)
        ) - 321.5
    ),
    '<',
    1e-5,
    'X interpolation'
);


# ============================================================
# Test 3:
#
# Y interpolation only.
#
# voxel = (1, 2.5, 3)
#
# value = 1 + 25 + 300
#       = 326
# ============================================================

my $world_y = voxel_to_world(
    $img,
    1, 2.5, 3
);

cmp_ok(
    abs(
        value_at_world_linear(
            $img,
            $world_y->at(0),
            $world_y->at(1),
            $world_y->at(2)
        ) - 326
    ),
    '<',
    1e-5,
    'Y interpolation'
);


# ============================================================
# Test 4:
#
# Z interpolation only.
#
# voxel = (1, 2, 3.5)
#
# value = 1 + 20 + 350
#       = 371
# ============================================================

my $world_z = voxel_to_world(
    $img,
    1, 2, 3.5
);

cmp_ok(
    abs(
        value_at_world_linear(
            $img,
            $world_z->at(0),
            $world_z->at(1),
            $world_z->at(2)
        ) - 371
    ),
    '<',
    1e-5,
    'Z interpolation'
);


# ============================================================
# Test 5:
#
# Full trilinear interpolation.
#
# voxel = (1.25, 2.5, 3.75)
#
# f = 1.25 + 10*2.5 + 100*3.75
#   = 1.25 + 25 + 375
#   = 401.25
# ============================================================

my $world_xyz = voxel_to_world(
    $img,
    1.25, 2.5, 3.75
);

cmp_ok(
    abs(
        value_at_world_linear(
            $img,
            $world_xyz->at(0),
            $world_xyz->at(1),
            $world_xyz->at(2)
        ) - 401.25
    ),
    '<',
    1e-5,
    'full trilinear interpolation'
);


# ============================================================
# Test 6:
#
# Another arbitrary point.
#
# voxel = (2.2, 3.1, 4.4)
#
# f = 2.2 + 31 + 440
#   = 473.2
# ============================================================

my $world_arbitrary = voxel_to_world(
    $img,
    2.2, 3.1, 4.4
);

cmp_ok(
    abs(
        value_at_world_linear(
            $img,
            $world_arbitrary->at(0),
            $world_arbitrary->at(1),
            $world_arbitrary->at(2)
        ) - 473.2
    ),
    '<',
    1e-5,
    'arbitrary trilinear interpolation'
);


# ============================================================
# Test 7:
#
# Lower boundary.
# ============================================================

is(
    value_at_world_linear(
        $img,
        100,
        200,
        300
    ),
    0,
    'lower image boundary'
);


# ============================================================
# Test 8:
#
# Upper boundary.
#
# voxel = (4,5,6)
#
# value = 4 + 50 + 600 = 654
# ============================================================

is(
    value_at_world_linear(
        $img,
        108,
        215,
        324
    ),
    654,
    'upper image boundary'
);


# ============================================================
# Test 9:
#
# Outside image.
# ============================================================

my $error;

{
    local $@;

    eval {
        value_at_world_linear(
            $img,
            99,
            200,
            300
        );
    };

    $error = $@;
}

ok(
    length($error),
    'world coordinate outside image is rejected'
);


# ============================================================
# Test 10:
#
# 4D image should be rejected by this 3D-only API.
#
# Construct a tiny 4D PDL directly.
# ============================================================

my $img4d = zeroes(float, 5, 6, 7, 2);

$error = '';

{
    local $@;

    eval {
        value_at_world_linear(
            $img4d,
            100,
            200,
            300
        );
    };

    $error = $@;
}

ok(
    length($error),
    '4D image rejected by 3D interpolation API'
);


done_testing;
