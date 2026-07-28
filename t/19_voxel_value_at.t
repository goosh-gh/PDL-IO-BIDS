use strict;
use warnings;

use Test::More;

use FindBin qw($Bin);
use File::Spec;

use PDL;
use PDL::IO::BIDS qw(
    read_bids
    voxel_value_at
);


# ============================================================
# Simple helper for expected exceptions.
# ============================================================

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


# ============================================================
# Create a minimal 3D NIfTI
#
# Dimensions:
#
#     4 x 3 x 2
#
# Value:
#
#     i + 4*j + 12*k
#
# Therefore:
#
#     (0,0,0) = 0
#     (1,0,0) = 1
#     (0,1,0) = 4
#     (0,0,1) = 12
#     (3,2,1) = 23
# ============================================================

sub make_3d_nifti {

    my ($file) = @_;

    my $header = "\0" x 348;

    substr($header, 0, 4) =
        pack('V', 348);

    my @dim = (
        3,
        4,
        3,
        2,
        1,
        1,
        1,
        1,
    );

    substr($header, 40, 16) =
        pack('s<8', @dim);

    substr($header, 70, 2) =
        pack('s<', 16);

    substr($header, 72, 2) =
        pack('s<', 32);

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

    substr($header, 108, 4) =
        pack('f<', 352);

    substr($header, 112, 4) =
        pack('f<', 0);

    substr($header, 116, 4) =
        pack('f<', 0);

    substr($header, 344, 4) =
        "n+1\0";


    my @values;

    for my $k (0 .. 1) {
        for my $j (0 .. 2) {
            for my $i (0 .. 3) {

                push @values,
                    $i + 4 * $j + 12 * $k;
            }
        }
    }


    open my $fh, '>:raw', $file
        or die "Cannot create $file: $!";

    print {$fh} $header;

    print {$fh} "\0\0\0\0";

    print {$fh} pack('f<*', @values);

    close $fh
        or die "Cannot close $file: $!";
}


# ============================================================
# Create a 4D NIfTI
#
# Dimensions:
#
#     4 x 3 x 2 x 5
#
# Value:
#
#     i
#   + 4*j
#   + 12*k
#   + 24*t
#
# ============================================================

sub make_4d_nifti {

    my ($file) = @_;

    my $header = "\0" x 348;

    substr($header, 0, 4) =
        pack('V', 348);

    my @dim = (
        4,
        4,
        3,
        2,
        5,
        1,
        1,
        1,
    );

    substr($header, 40, 16) =
        pack('s<8', @dim);

    substr($header, 70, 2) =
        pack('s<', 16);

    substr($header, 72, 2) =
        pack('s<', 32);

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

    substr($header, 108, 4) =
        pack('f<', 352);

    substr($header, 112, 4) =
        pack('f<', 0);

    substr($header, 116, 4) =
        pack('f<', 0);

    substr($header, 344, 4) =
        "n+1\0";


    my @values;

    for my $t (0 .. 4) {
        for my $k (0 .. 1) {
            for my $j (0 .. 2) {
                for my $i (0 .. 3) {

                    push @values,
                        $i
                        + 4  * $j
                        + 12 * $k
                        + 24 * $t;
                }
            }
        }
    }


    open my $fh, '>:raw', $file
        or die "Cannot create $file: $!";

    print {$fh} $header;

    print {$fh} "\0\0\0\0";

    print {$fh} pack('f<*', @values);

    close $fh
        or die "Cannot close $file: $!";
}


# ============================================================
# 3D test
# ============================================================

my $file3d = File::Spec->catfile(
    $Bin,
    'data',
    'test_voxel_value_at_3d.nii'
);

make_3d_nifti($file3d);

my $img3d = read_bids($file3d);


is_deeply(
    [ $img3d->dims ],
    [ 4, 3, 2 ],
    '3D dimensions'
);


is(
    voxel_value_at($img3d, 0, 0, 0),
    0,
    '3D (0,0,0) = 0'
);

is(
    voxel_value_at($img3d, 1, 0, 0),
    1,
    '3D (1,0,0) = 1'
);

is(
    voxel_value_at($img3d, 0, 1, 0),
    4,
    '3D (0,1,0) = 4'
);

is(
    voxel_value_at($img3d, 0, 0, 1),
    12,
    '3D (0,0,1) = 12'
);

is(
    voxel_value_at($img3d, 3, 2, 1),
    23,
    '3D last voxel = 23'
);


# ============================================================
# 3D argument count errors
# ============================================================

dies_ok(
    sub {
        voxel_value_at($img3d, 1, 2);
    },
    '3D: too few indices rejected'
);

dies_ok(
    sub {
        voxel_value_at($img3d, 1, 2, 1, 0);
    },
    '3D: too many indices rejected'
);


# ============================================================
# 3D fractional indices
# ============================================================

dies_ok(
    sub {
        voxel_value_at($img3d, 1.5, 0, 0);
    },
    '3D: fractional X rejected'
);

dies_ok(
    sub {
        voxel_value_at($img3d, 0, 1.5, 0);
    },
    '3D: fractional Y rejected'
);

dies_ok(
    sub {
        voxel_value_at($img3d, 0, 0, 1.5);
    },
    '3D: fractional Z rejected'
);


# ============================================================
# 3D bounds
# ============================================================

dies_ok(
    sub {
        voxel_value_at($img3d, -1, 0, 0);
    },
    '3D: negative X rejected'
);

dies_ok(
    sub {
        voxel_value_at($img3d, 4, 0, 0);
    },
    '3D: X == dimension rejected'
);

dies_ok(
    sub {
        voxel_value_at($img3d, 0, 3, 0);
    },
    '3D: Y == dimension rejected'
);

dies_ok(
    sub {
        voxel_value_at($img3d, 0, 0, 2);
    },
    '3D: Z == dimension rejected'
);


# ============================================================
# 4D test
# ============================================================

my $file4d = File::Spec->catfile(
    $Bin,
    'data',
    'test_voxel_value_at_4d.nii'
);

make_4d_nifti($file4d);

my $img4d = read_bids($file4d);


is_deeply(
    [ $img4d->dims ],
    [ 4, 3, 2, 5 ],
    '4D dimensions'
);


# ------------------------------------------------------------
# Selected 4D coordinates
# ------------------------------------------------------------

is(
    voxel_value_at($img4d, 0, 0, 0, 0),
    0,
    '4D (0,0,0,0) = 0'
);

is(
    voxel_value_at($img4d, 1, 0, 0, 0),
    1,
    '4D (1,0,0,0) = 1'
);

is(
    voxel_value_at($img4d, 0, 1, 0, 0),
    4,
    '4D (0,1,0,0) = 4'
);

is(
    voxel_value_at($img4d, 0, 0, 1, 0),
    12,
    '4D (0,0,1,0) = 12'
);

is(
    voxel_value_at($img4d, 0, 0, 0, 1),
    24,
    '4D (0,0,0,1) = 24'
);


# ------------------------------------------------------------
# Arbitrary 4D coordinate
#
# (3,2,1,4):
#
#     3 + 4*2 + 12*1 + 24*4
#     = 119
# ------------------------------------------------------------

is(
    voxel_value_at($img4d, 3, 2, 1, 4),
    119,
    '4D last voxel = 119'
);


# ============================================================
# 4D argument count errors
# ============================================================

dies_ok(
    sub {
        voxel_value_at($img4d, 1, 2, 1);
    },
    '4D: too few indices rejected'
);

dies_ok(
    sub {
        voxel_value_at($img4d, 1, 2, 1, 0, 0);
    },
    '4D: too many indices rejected'
);


# ============================================================
# 4D fractional index
# ============================================================

dies_ok(
    sub {
        voxel_value_at($img4d, 1.5, 0, 0, 0);
    },
    '4D: fractional X rejected'
);

dies_ok(
    sub {
        voxel_value_at($img4d, 0, 1, 0, 1.5);
    },
    '4D: fractional T rejected'
);


# ============================================================
# 4D bounds
# ============================================================

dies_ok(
    sub {
        voxel_value_at($img4d, -1, 0, 0, 0);
    },
    '4D: negative X rejected'
);

dies_ok(
    sub {
        voxel_value_at($img4d, 4, 0, 0, 0);
    },
    '4D: X == dimension rejected'
);

dies_ok(
    sub {
        voxel_value_at($img4d, 0, 3, 0, 0);
    },
    '4D: Y == dimension rejected'
);

dies_ok(
    sub {
        voxel_value_at($img4d, 0, 0, 2, 0);
    },
    '4D: Z == dimension rejected'
);

dies_ok(
    sub {
        voxel_value_at($img4d, 0, 0, 0, 5);
    },
    '4D: T == dimension rejected'
);


done_testing;
