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
    'test_sform.nii'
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
# Modify sform directly in NIfTI-1 header
#
# sform_code : byte 254
#
# srow_x : byte 280
# srow_y : byte 296
# srow_z : byte 312
# ------------------------------------------------------------

open my $fh, '+<:raw', $file
    or die "Cannot open $file: $!";


# sform_code = 1
seek($fh, 254, 0)
    or die "Cannot seek to sform_code: $!";

print {$fh} pack('s<', 1);


# srow_x = [1.0, 0.0, 0.0, -90.0]
seek($fh, 280, 0)
    or die "Cannot seek to srow_x: $!";

print {$fh} pack(
    'f<4',
    1.0, 0.0, 0.0, -90.0
);


# srow_y = [0.0, 1.0, 0.0, -126.0]
seek($fh, 296, 0)
    or die "Cannot seek to srow_y: $!";

print {$fh} pack(
    'f<4',
    0.0, 1.0, 0.0, -126.0
);


# srow_z = [0.0, 0.0, 1.2, -72.0]
seek($fh, 312, 0)
    or die "Cannot seek to srow_z: $!";

print {$fh} pack(
    'f<4',
    0.0, 0.0, 1.2, -72.0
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
# sform code
# ------------------------------------------------------------

is(
    $nhdr->{sform_code},
    1,
    'sform_code = 1'
);


# ------------------------------------------------------------
# sform rows
# ------------------------------------------------------------

is_deeply(
    $nhdr->{srow_x},
    [ 1.0, 0.0, 0.0, -90.0 ],
    'srow_x is correct'
);

is_deeply(
    $nhdr->{srow_y},
    [ 0.0, 1.0, 0.0, -126.0 ],
    'srow_y is correct'
);

# Floating-point values should be compared approximately.
ok(
    abs($nhdr->{srow_z}->[0] - 0.0) < 1e-6,
    'srow_z[0] = 0'
);

ok(
    abs($nhdr->{srow_z}->[1] - 0.0) < 1e-6,
    'srow_z[1] = 0'
);

ok(
    abs($nhdr->{srow_z}->[2] - 1.2) < 1e-6,
    'srow_z[2] = 1.2'
);

ok(
    abs($nhdr->{srow_z}->[3] + 72.0) < 1e-6,
    'srow_z[3] = -72'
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
