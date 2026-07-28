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
# Helper: create a minimal NIfTI-1 file
#
# scl_slope == 0 means "no scaling".
#
# Therefore:
#
#     stored value -> returned value
#
# regardless of scl_inter.
# ============================================================

sub make_test_nifti {
    my ($file, $slope, $inter) = @_;

    my $header = "\0" x 348;

    # sizeof_hdr = 348
    substr($header, 0, 4) =
        pack('V', 348);

    # Dimensions: 4 x 1 x 1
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

    # datatype = FLOAT32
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
    substr($header, 108, 4) =
        pack('f<', 352);

    # scl_slope
    substr($header, 112, 4) =
        pack('f<', $slope);

    # scl_inter
    substr($header, 116, 4) =
        pack('f<', $inter);

    # magic = n+1
    substr($header, 344, 4) =
        "n+1\0";


    # Stored values
    my @stored = (
        10.0,
        20.0,
        30.0,
        40.0,
    );


    open my $fh, '>:raw', $file
        or die "Cannot create $file: $!";

    print {$fh} $header;

    # bytes 348..351
    print {$fh} "\0\0\0\0";

    # Actual voxel data
    print {$fh} pack('f<4', @stored);

    close $fh
        or die "Cannot close $file: $!";
}


# ============================================================
# Test 1
#
# scl_slope = 0
# scl_inter = 0
#
# No scaling.
# ============================================================

my $file1 = File::Spec->catfile(
    $Bin,
    'data',
    'test_scaling_zero.nii'
);

make_test_nifti(
    $file1,
    0,
    0
);

my $img1 = read_bids($file1);

is(
    voxel_value($img1, 0, 0, 0),
    10,
    'slope=0: 10 remains 10'
);

is(
    voxel_value($img1, 1, 0, 0),
    20,
    'slope=0: 20 remains 20'
);

is(
    voxel_value($img1, 2, 0, 0),
    30,
    'slope=0: 30 remains 30'
);

is(
    voxel_value($img1, 3, 0, 0),
    40,
    'slope=0: 40 remains 40'
);


# ============================================================
# Test 2
#
# scl_slope = 0
# scl_inter = 100
#
# IMPORTANT:
#
# slope=0 means NO scaling.
# scl_inter must NOT be applied.
#
# Therefore:
#
#     10 -> 10
#     20 -> 20
#     30 -> 30
#     40 -> 40
# ============================================================

my $file2 = File::Spec->catfile(
    $Bin,
    'data',
    'test_scaling_zero_intercept.nii'
);

make_test_nifti(
    $file2,
    0,
    100
);

my $img2 = read_bids($file2);

is(
    voxel_value($img2, 0, 0, 0),
    10,
    'slope=0, intercept=100: 10 remains 10'
);

is(
    voxel_value($img2, 1, 0, 0),
    20,
    'slope=0, intercept=100: 20 remains 20'
);

is(
    voxel_value($img2, 2, 0, 0),
    30,
    'slope=0, intercept=100: 30 remains 30'
);

is(
    voxel_value($img2, 3, 0, 0),
    40,
    'slope=0, intercept=100: 40 remains 40'
);


# ============================================================
# Test 3
#
# Confirm that normal scaling still works after the
# slope=0 cases.
# ============================================================

my $file3 = File::Spec->catfile(
    $Bin,
    'data',
    'test_scaling_zero_normal.nii'
);

make_test_nifti(
    $file3,
    2,
    100
);

my $img3 = read_bids($file3);

is(
    voxel_value($img3, 0, 0, 0),
    120,
    'slope=2, intercept=100: 10 -> 120'
);

is(
    voxel_value($img3, 1, 0, 0),
    140,
    'slope=2, intercept=100: 20 -> 140'
);

is(
    voxel_value($img3, 2, 0, 0),
    160,
    'slope=2, intercept=100: 30 -> 160'
);

is(
    voxel_value($img3, 3, 0, 0),
    180,
    'slope=2, intercept=100: 40 -> 180'
);


done_testing;
