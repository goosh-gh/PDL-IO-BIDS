use strict;
use warnings;

use Test::More;

use FindBin qw($Bin);
use File::Spec;

use PDL;
use PDL::IO::Nifti;
use PDL::IO::BIDS qw(read_bids affine voxel_to_world);


my $file = File::Spec->catfile(
    $Bin,
    'data',
    'test_affine.nii'
);


# ------------------------------------------------------------
# Create test NIfTI
# ------------------------------------------------------------

my $nii = PDL::IO::Nifti->new;

my $data = sequence(
    float,
    10, 20, 30
);

$nii->img($data);
$nii->write_nii($file);


# ------------------------------------------------------------
# Set sform
#
# x = 2*i + 0.1*j + 0*k - 90
# y = 0*i + 3*j + 0.2*k - 126
# z = 0*i + 0*j + 4*k - 72
# ------------------------------------------------------------

open my $fh, '+<:raw', $file
    or die "Cannot open $file: $!";


# sform_code = 1

seek($fh, 254, 0)
    or die "Cannot seek to sform_code: $!";

print {$fh} pack('s<', 1);


# srow_x

seek($fh, 280, 0)
    or die "Cannot seek to srow_x: $!";

print {$fh} pack(
    'f<4',
    2.0, 0.1, 0.0, -90.0
);


# srow_y

seek($fh, 296, 0)
    or die "Cannot seek to srow_y: $!";

print {$fh} pack(
    'f<4',
    0.0, 3.0, 0.2, -126.0
);


# srow_z

seek($fh, 312, 0)
    or die "Cannot seek to srow_z: $!";

print {$fh} pack(
    'f<4',
    0.0, 0.0, 4.0, -72.0
);


close $fh
    or die "Cannot close $file: $!";


# ------------------------------------------------------------
# Read
# ------------------------------------------------------------

my $img = read_bids($file);


# ------------------------------------------------------------
# Affine
# ------------------------------------------------------------

my $A = affine($img);


isa_ok(
    $A,
    'PDL',
    'affine result'
);


is_deeply(
    [ $A->dims ],
    [ 4, 4 ],
    'affine is 4 x 4'
);


# ------------------------------------------------------------
# Check matrix
# ------------------------------------------------------------

my @expected = (
    [ 2.0, 0.1, 0.0, -90.0 ],
    [ 0.0, 3.0, 0.2, -126.0 ],
    [ 0.0, 0.0, 4.0, -72.0 ],
    [ 0.0, 0.0, 0.0, 1.0 ],
);


for my $j (0 .. 3) {
    for my $i (0 .. 3) {

        ok(
            abs($A->at($i, $j) - $expected[$j][$i]) < 1e-6,
            "A[$j,$i] is correct"
        );
    }
}


# ------------------------------------------------------------
# voxel -> world
#
# voxel = (10, 20, 30)
#
# x = 2*10 + 0.1*20 - 90
#   = -68
#
# y = 3*20 + 0.2*30 - 126
#   = -60
#
# z = 4*30 - 72
#   = 48
# ------------------------------------------------------------

my $xyz = voxel_to_world(
    $img,
    10, 20, 30
);


isa_ok(
    $xyz,
    'PDL',
    'voxel_to_world result'
);


is_deeply(
    [ $xyz->dims ],
    [ 3 ],
    'world coordinate is 3-element PDL'
);


ok(
    abs($xyz->at(0) + 68) < 1e-6,
    'world X = -68'
);

ok(
    abs($xyz->at(1) + 60) < 1e-6,
    'world Y = -60'
);

ok(
    abs($xyz->at(2) - 48) < 1e-6,
    'world Z = 48'
);


done_testing;
