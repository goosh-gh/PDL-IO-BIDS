use strict;
use warnings;

use Test::More;

use FindBin qw($Bin);
use File::Spec;

use PDL;
use PDL::IO::Nifti;
use PDL::IO::BIDS qw(read_bids);


my $file = File::Spec->catfile(
    $Bin,
    'data',
    'test_qform.nii'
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
# Modify qform directly in NIfTI-1 header
#
# qform_code : byte 252
# sform_code : byte 254
#
# quatern_b : byte 256
# quatern_c : byte 260
# quatern_d : byte 264
#
# qoffset_x : byte 268
# qoffset_y : byte 272
# qoffset_z : byte 276
# ------------------------------------------------------------

open my $fh, '+<:raw', $file
    or die "Cannot open $file: $!";


# qform_code = 1
seek($fh, 252, 0)
    or die "Cannot seek to qform_code: $!";

print {$fh} pack('s<', 1);


# Make sform unavailable so that this test
# specifically exercises qform metadata.
seek($fh, 254, 0)
    or die "Cannot seek to sform_code: $!";

print {$fh} pack('s<', 0);


# Quaternion parameters
seek($fh, 256, 0)
    or die "Cannot seek to quaternion: $!";

print {$fh} pack(
    'f<3',
    0.1, 0.2, 0.3
);


# qoffset
seek($fh, 268, 0)
    or die "Cannot seek to qoffset: $!";

print {$fh} pack(
    'f<3',
    -90.0, -126.0, -72.0
);


close $fh
    or die "Cannot close $file: $!";


# ------------------------------------------------------------
# Read
# ------------------------------------------------------------

my $img = read_bids($file);

my $nhdr =
    $img->hdr->{_nifti_header};


# ------------------------------------------------------------
# qform code
# ------------------------------------------------------------

is(
    $nhdr->{qform_code},
    1,
    'qform_code = 1'
);


# ------------------------------------------------------------
# sform should be disabled
# ------------------------------------------------------------

is(
    $nhdr->{sform_code},
    0,
    'sform_code = 0'
);


# ------------------------------------------------------------
# Quaternion
# ------------------------------------------------------------

ok(
    abs($nhdr->{quatern_b} - 0.1) < 1e-6,
    'quatern_b = 0.1'
);

ok(
    abs($nhdr->{quatern_c} - 0.2) < 1e-6,
    'quatern_c = 0.2'
);

ok(
    abs($nhdr->{quatern_d} - 0.3) < 1e-6,
    'quatern_d = 0.3'
);


# ------------------------------------------------------------
# qoffset
# ------------------------------------------------------------

ok(
    abs($nhdr->{qoffset_x} + 90.0) < 1e-6,
    'qoffset_x = -90'
);

ok(
    abs($nhdr->{qoffset_y} + 126.0) < 1e-6,
    'qoffset_y = -126'
);

ok(
    abs($nhdr->{qoffset_z} + 72.0) < 1e-6,
    'qoffset_z = -72'
);


# ------------------------------------------------------------
# Dimensions
# ------------------------------------------------------------

is_deeply(
    [ $img->dims ],
    [ 10, 20, 30 ],
    'dimensions preserved'
);


done_testing;
