use strict;
use warnings;

use Test::More;

use FindBin qw($Bin);
use File::Spec;

use PDL;
use PDL::IO::Nifti;
use PDL::IO::BIDS qw(
    read_bids
    affine
    voxel_to_world
    world_to_voxel
);


my $file = File::Spec->catfile(
    $Bin,
    'data',
    'test_affine_inverse.nii'
);


# ============================================================
# Create test NIfTI
# ============================================================

my $nii = PDL::IO::Nifti->new;

my $data = sequence(
    float,
    10, 20, 30
);

$nii->img($data);
$nii->write_nii($file);


# ============================================================
# sform
#
# Deliberately use a non-trivial affine including shear.
#
# x = 2*i + 0.1*j + 0.3*k - 90
# y = 0.2*i + 3*j + 0.4*k - 126
# z = 0.1*i + 0.5*j + 4*k - 72
# ============================================================

open my $fh, '+<:raw', $file
    or die "Cannot open $file: $!";


# sform_code = 1

seek($fh, 254, 0)
    or die "Cannot seek to sform_code: $!";

print {$fh} pack('s<', 1);


# qform_code = 0

seek($fh, 252, 0)
    or die "Cannot seek to qform_code: $!";

print {$fh} pack('s<', 0);


# srow_x

seek($fh, 280, 0)
    or die "Cannot seek to srow_x: $!";

print {$fh} pack(
    'f<4',
    2.0,
    0.1,
    0.3,
    -90.0
);


# srow_y

seek($fh, 296, 0)
    or die "Cannot seek to srow_y: $!";

print {$fh} pack(
    'f<4',
    0.2,
    3.0,
    0.4,
    -126.0
);


# srow_z

seek($fh, 312, 0)
    or die "Cannot seek to srow_z: $!";

print {$fh} pack(
    'f<4',
    0.1,
    0.5,
    4.0,
    -72.0
);


close $fh
    or die "Cannot close $file: $!";


# ============================================================
# Read
# ============================================================

my $img = read_bids($file);


# ============================================================
# Check affine
# ============================================================

my $A = affine($img);

is_deeply(
    [ $A->dims ],
    [ 4, 4 ],
    'affine is 4 x 4'
);


# ============================================================
# voxel -> world
# ============================================================

my $voxel = [ 10, 20, 30 ];

my $world = voxel_to_world(
    $img,
    @{$voxel}
);

is_deeply(
    [ $world->dims ],
    [ 3 ],
    'world coordinate is 3-element PDL'
);


# Expected:
#
# x = 2*10 + 0.1*20 + 0.3*30 - 90
#   = -61
#
# y = 0.2*10 + 3*20 + 0.4*30 - 126
#   = -60
#
# z = 0.1*10 + 0.5*20 + 4*30 - 72
#   = 51


ok(
    abs($world->at(0) + 59) < 1e-5,
    'world X = -59'
);

ok(
    abs($world->at(1) + 52) < 1e-5,
    'world Y = -52'
);

ok(
    abs($world->at(2) - 59) < 1e-5,
    'world Z = 59'
);

# ok(
#    abs($world->at(0) + 61) < 1e-5,
#    'world X = -61'
#);
#
#ok(
#    abs($world->at(1) + 60) < 1e-5,
#    'world Y = -60'
#);
#
#ok(
#    abs($world->at(2) - 51) < 1e-5,
#    'world Z = 51'
#);


# ============================================================
# world -> voxel
# ============================================================

my $back = world_to_voxel(
    $img,
    $world->at(0),
    $world->at(1),
    $world->at(2)
);

is_deeply(
    [ $back->dims ],
    [ 3 ],
    'voxel coordinate is 3-element PDL'
);


ok(
    abs($back->at(0) - 10) < 1e-5,
    'inverse X = 10'
);

ok(
    abs($back->at(1) - 20) < 1e-5,
    'inverse Y = 20'
);

ok(
    abs($back->at(2) - 30) < 1e-5,
    'inverse Z = 30'
);


# ============================================================
# Several arbitrary voxel coordinates
#
# This tests the inverse more thoroughly.
# ============================================================

my @points = (
    [ 0,  0,  0 ],
    [ 1,  2,  3 ],
    [ 5, 10, 15 ],
    [ 9, 19, 29 ],
    [ 2.5, 7.25, 13.5 ],
);


for my $p (@points) {

    my $w = voxel_to_world(
        $img,
        @{$p}
    );

    my $v = world_to_voxel(
        $img,
        $w->at(0),
        $w->at(1),
        $w->at(2)
    );

    for my $axis (0 .. 2) {

        ok(
            abs($v->at($axis) - $p->[$axis]) < 1e-5,
            sprintf(
                'round trip point (%s,%s,%s), axis %d',
                @{$p},
                $axis
            )
        );
    }
}


done_testing;
