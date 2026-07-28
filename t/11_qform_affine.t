use strict;
use warnings;

use Test::More;

use FindBin qw($Bin);
use File::Spec;
use POSIX qw(sqrt);

use PDL;
use PDL::IO::Nifti;
use PDL::IO::BIDS qw(
    read_bids
    affine
    voxel_to_world
);


my $file = File::Spec->catfile(
    $Bin,
    'data',
    'test_qform_affine.nii'
);


# ============================================================
# Create a simple NIfTI image
# ============================================================

my $nii = PDL::IO::Nifti->new;

my $data = sequence(
    float,
    10, 20, 30
);

$nii->img($data);
$nii->write_nii($file);


# ============================================================
# Modify NIfTI-1 header
#
# qform:
#
#   90 degree rotation around Z axis
#
# quaternion:
#
#   a = cos(45°) = sqrt(0.5)
#   b = 0
#   c = 0
#   d = sin(45°) = sqrt(0.5)
#
# voxel sizes:
#
#   dx = 2
#   dy = 3
#   dz = 4
#
# qfac = -1
#
# offsets:
#
#   x = 10
#   y = 20
#   z = 30
# ============================================================

open my $fh, '+<:raw', $file
    or die "Cannot open $file: $!";


my $s = sqrt(0.5);


# ------------------------------------------------------------
# qform_code = 1
# ------------------------------------------------------------

seek($fh, 252, 0)
    or die "Cannot seek to qform_code: $!";

print {$fh} pack('s<', 1);


# ------------------------------------------------------------
# sform_code = 0
#
# Force affine() to use qform.
# ------------------------------------------------------------

seek($fh, 254, 0)
    or die "Cannot seek to sform_code: $!";

print {$fh} pack('s<', 0);


# ------------------------------------------------------------
# quaternion
#
# b = 0
# c = 0
# d = sqrt(0.5)
# ------------------------------------------------------------

seek($fh, 256, 0)
    or die "Cannot seek to quaternion: $!";

print {$fh} pack(
    'f<3',
    0.0,
    0.0,
    $s
);


# ------------------------------------------------------------
# qoffset
# ------------------------------------------------------------

seek($fh, 268, 0)
    or die "Cannot seek to qoffset: $!";

print {$fh} pack(
    'f<3',
    10.0,
    20.0,
    30.0
);


# ------------------------------------------------------------
# pixdim
#
# pixdim[0] = qfac = -1
# pixdim[1] = 2
# pixdim[2] = 3
# pixdim[3] = 4
# ------------------------------------------------------------

seek($fh, 76, 0)
    or die "Cannot seek to pixdim: $!";

print {$fh} pack(
    'f<8',
    -1.0,
    2.0,
    3.0,
    4.0,
    0.0,
    0.0,
    0.0,
    0.0
);


close $fh
    or die "Cannot close $file: $!";


# ============================================================
# Read
# ============================================================

my $img = read_bids($file);


# ============================================================
# Header checks
# ============================================================

my $h = $img->hdr->{_nifti_header};


is(
    $h->{qform_code},
    1,
    'qform_code = 1'
);

is(
    $h->{sform_code},
    0,
    'sform_code = 0'
);


ok(
    abs($h->{pixdim}->[0] + 1.0) < 1e-6,
    'qfac = -1'
);

ok(
    abs($h->{pixdim}->[1] - 2.0) < 1e-6,
    'pixdim[1] = 2'
);

ok(
    abs($h->{pixdim}->[2] - 3.0) < 1e-6,
    'pixdim[2] = 3'
);

ok(
    abs($h->{pixdim}->[3] - 4.0) < 1e-6,
    'pixdim[3] = 4'
);


# ============================================================
# Affine
# ============================================================

my $A = affine($img);


isa_ok(
    $A,
    'PDL',
    'qform affine'
);


is_deeply(
    [ $A->dims ],
    [ 4, 4 ],
    'affine is 4 x 4'
);


# ============================================================
# Expected mathematical affine
#
# Quaternion represents:
#
#       [ 0 -1  0 ]
# R =   [ 1  0  0 ]
#       [ 0  0  1 ]
#
# voxel sizes:
#
#       dx=2 dy=3 dz=4
#
# qfac=-1 affects the third axis.
#
# Therefore:
#
#       [ 0 -3  0  10 ]
#       [ 2  0  0  20 ]
#       [ 0  0 -4  30 ]
#       [ 0  0  0   1 ]
# ============================================================

my @expected = (
    [ 0.0, -3.0,  0.0, 10.0 ],
    [ 2.0,  0.0,  0.0, 20.0 ],
    [ 0.0,  0.0, -4.0, 30.0 ],
    [ 0.0,  0.0,  0.0,  1.0 ],
);


# PDL access is A->at(column,row).
for my $row (0 .. 3) {
    for my $col (0 .. 3) {

        ok(
            abs(
                $A->at($col, $row)
                - $expected[$row][$col]
            ) < 1e-5,
            "affine[$row,$col]"
        );
    }
}


# ============================================================
# voxel -> world
#
# voxel = (10,20,30)
#
# x = 0*10 + (-3)*20 + 0*30 + 10
#   = -50
#
# y = 2*10 + 0*20 + 0*30 + 20
#   = 40
#
# z = 0*10 + 0*20 + (-4)*30 + 30
#   = -90
# ============================================================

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
    abs($xyz->at(0) + 50) < 1e-5,
    'world X = -50'
);

ok(
    abs($xyz->at(1) - 40) < 1e-5,
    'world Y = 40'
);

ok(
    abs($xyz->at(2) + 90) < 1e-5,
    'world Z = -90'
);


done_testing;
