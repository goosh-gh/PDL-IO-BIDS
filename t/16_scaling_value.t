use strict;
use warnings;

use Test::More;

use FindBin qw($Bin);
use File::Spec;

use PDL;
use PDL::IO::BIDS qw(
    read_bids
    voxel_value
);


# ============================================================
# Create a minimal NIfTI-1 file directly.
#
# Stored values:
#
#     10, 20, 30, 40
#
# NIfTI scaling:
#
#     scl_slope = 2
#     scl_inter = 100
#
# Therefore read_bids() must return:
#
#     120, 140, 160, 180
#
# ============================================================

my $file = File::Spec->catfile(
    $Bin,
    'data',
    'test_scaling_value.nii'
);


# ------------------------------------------------------------
# NIfTI-1 header
# ------------------------------------------------------------

my $header = "\0" x 348;


# sizeof_hdr = 348
substr($header, 0, 4) =
    pack('V', 348);


# dim[0..7]
#
# 3 dimensions:
#
#     4 x 1 x 1
#
my @dim = (
    3,
    4,
    1,
    1,
    1,
    1,
    1,
    1,
);

substr($header, 40, 16) =
    pack('s<8', @dim);


# datatype = FLOAT32 = 16
substr($header, 70, 2) =
    pack('s<', 16);


# bitpix = 32
substr($header, 72, 2) =
    pack('s<', 32);


# pixdim
my @pixdim = (
    0,
    1,
    1,
    1,
    1,
    1,
    1,
    1,
);

substr($header, 76, 32) =
    pack('f<8', @pixdim);


# vox_offset = 352
#
# NIfTI-1 single-file format:
#
#     header = 348 bytes
#     extension/padding = 4 bytes
#     data begins at byte 352
#
substr($header, 108, 4) =
    pack('f<', 352);


# ------------------------------------------------------------
# NIfTI scaling
# ------------------------------------------------------------

substr($header, 112, 4) =
    pack('f<', 2.0);

substr($header, 116, 4) =
    pack('f<', 100.0);


# ------------------------------------------------------------
# magic = n+1
# ------------------------------------------------------------

substr($header, 344, 4) =
    "n+1\0";


# ------------------------------------------------------------
# Stored voxel values
# ------------------------------------------------------------

my @stored = (
    10.0,
    20.0,
    30.0,
    40.0,
);


# ------------------------------------------------------------
# Write NIfTI file
# ------------------------------------------------------------

open my $fh, '>:raw', $file
    or die "Cannot create $file: $!";

print {$fh} $header;

# 4 bytes between the 348-byte header and vox_offset=352
print {$fh} "\0\0\0\0";

# Stored values, NOT scaled
print {$fh} pack('f<4', @stored);

close $fh
    or die "Cannot close $file: $!";


# ============================================================
# Read through PDL::IO::BIDS
# ============================================================

my $img = read_bids($file);


# ============================================================
# Dimensions
# ============================================================

is_deeply(
    [ $img->dims ],
    [ 4, 1, 1 ],
    'scaled image dimensions'
);


# ============================================================
# Scaling
#
# physical value =
#
#     stored * scl_slope + scl_inter
#
# ============================================================

is(
    voxel_value($img, 0, 0, 0),
    120,
    'scaled value 10 -> 120'
);

is(
    voxel_value($img, 1, 0, 0),
    140,
    'scaled value 20 -> 140'
);

is(
    voxel_value($img, 2, 0, 0),
    160,
    'scaled value 30 -> 160'
);

is(
    voxel_value($img, 3, 0, 0),
    180,
    'scaled value 40 -> 180'
);


# ============================================================
# Make sure scaling was actually applied
# ============================================================

isnt(
    voxel_value($img, 0, 0, 0),
    10,
    'scaling was actually applied'
);

isnt(
    voxel_value($img, 3, 0, 0),
    40,
    'scaling was actually applied at upper voxel'
);


done_testing;
