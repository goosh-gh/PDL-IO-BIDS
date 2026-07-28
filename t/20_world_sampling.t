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
    value_at_world
);


# ============================================================
# Create a minimal NIfTI-1 image with a known sform.
#
# Image dimensions:
#
#     5 x 6 x 7
#
# Stored value:
#
#     value = i + 10*j + 100*k
#
# Therefore:
#
#     (1,2,3) = 321
#
#
# World transform:
#
#     X = 2*i + 100
#     Y = 3*j + 200
#     Z = 4*k + 300
#
# ============================================================

my $file = File::Spec->catfile(
    $Bin,
    'data',
    'test_world_sampling.nii'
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
# pixdim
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
# No scaling
# ------------------------------------------------------------

substr($header, 112, 4) =
    pack('f<', 0);

substr($header, 116, 4) =
    pack('f<', 0);


# ------------------------------------------------------------
# sform_code = 1
#
# srow_x/y/z define:
#
# X = 2*i + 100
# Y = 3*j + 200
# Z = 4*k + 300
# ------------------------------------------------------------

substr($header, 254, 2) =
    pack('s<', 1);


my @srow_x = (
    2, 0, 0, 100
);

my @srow_y = (
    0, 3, 0, 200
);

my @srow_z = (
    0, 0, 4, 300
);

substr($header, 280, 16) =
    pack('f<4', @srow_x);

substr($header, 296, 16) =
    pack('f<4', @srow_y);

substr($header, 312, 16) =
    pack('f<4', @srow_z);


# ------------------------------------------------------------
# magic
# ------------------------------------------------------------

substr($header, 344, 4) =
    "n+1\0";


# ------------------------------------------------------------
# Generate image data
#
# value = i + 10*j + 100*k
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
# Write NIfTI
# ------------------------------------------------------------

open my $fh, '>:raw', $file
    or die "Cannot create $file: $!";

print {$fh} $header;

# 348 -> 352
print {$fh} "\0\0\0\0";

print {$fh} pack('f<*', @values);

close $fh
    or die "Cannot close $file: $!";


# ============================================================
# Read
# ============================================================

my $img = read_bids($file);


# ============================================================
# Basic dimensions
# ============================================================

is_deeply(
    [ $img->dims ],
    [ 5, 6, 7 ],
    'image dimensions'
);


# ============================================================
# Direct voxel value
# ============================================================

is(
    voxel_value_at($img, 1, 2, 3),
    321,
    'voxel (1,2,3) = 321'
);


# ============================================================
# voxel -> world
#
# (1,2,3)
#
# X = 2*1 + 100 = 102
# Y = 3*2 + 200 = 206
# Z = 4*3 + 300 = 312
# ============================================================

my $world = voxel_to_world(
    $img,
    1, 2, 3
);

is(
    $world->at(0),
    102,
    'voxel X -> world X'
);

is(
    $world->at(1),
    206,
    'voxel Y -> world Y'
);

is(
    $world->at(2),
    312,
    'voxel Z -> world Z'
);


# ============================================================
# world -> voxel
# ============================================================

my $voxel = world_to_voxel(
    $img,
    102, 206, 312
);

is(
    $voxel->at(0),
    1,
    'world X -> voxel X'
);

is(
    $voxel->at(1),
    2,
    'world Y -> voxel Y'
);

is(
    $voxel->at(2),
    3,
    'world Z -> voxel Z'
);


# ============================================================
# value_at_world
#
# Exact world coordinate should return voxel (1,2,3)
# and therefore value 321.
# ============================================================

is(
    value_at_world(
        $img,
        102, 206, 312
    ),
    321,
    'exact world coordinate -> voxel value'
);


# ============================================================
# Nearest-neighbor sampling
#
# voxel coordinate:
#
#     (1.2, 2.1, 3.1)
#
# nearest voxel:
#
#     (1, 2, 3)
#
# expected value:
#
#     321
# ============================================================

my $world_near = voxel_to_world(
    $img,
    1.2, 2.1, 3.1
);

is(
    value_at_world(
        $img,
        $world_near->at(0),
        $world_near->at(1),
        $world_near->at(2)
    ),
    321,
    'nearest-neighbor sampling'
);


# ============================================================
# Another nearest-neighbor test
#
# voxel coordinate:
#
#     (2.2, 3.1, 4.1)
#
# nearest voxel:
#
#     (2,3,4)
#
# value:
#
#     2 + 10*3 + 100*4 = 432
# ============================================================

my $world_near2 = voxel_to_world(
    $img,
    2.2, 3.1, 4.1
);

is(
    value_at_world(
        $img,
        $world_near2->at(0),
        $world_near2->at(1),
        $world_near2->at(2)
    ),
    432,
    'second nearest-neighbor sample'
);


# ============================================================
# Out-of-bounds world coordinate
# ============================================================

my $error;

{
    local $@;

    eval {
        value_at_world(
            $img,
            1000, 200, 300
        );
    };

    $error = $@;
}

ok(
    length($error),
    'out-of-bounds world coordinate is rejected'
);


done_testing;
