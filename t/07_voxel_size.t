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
    'test_voxel_size.nii'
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
# Modify pixdim directly in NIfTI-1 header
#
# pixdim[0] : byte 76
# pixdim[1] : byte 80
# pixdim[2] : byte 84
# pixdim[3] : byte 88
# ------------------------------------------------------------

open my $fh, '+<:raw', $file
    or die "Cannot open $file: $!";


seek($fh, 80, 0)
    or die "Cannot seek to pixdim[1]: $!";

print {$fh} pack('f<', 1.0);
print {$fh} pack('f<', 1.0);
print {$fh} pack('f<', 1.2);


close $fh
    or die "Cannot close $file: $!";


# ------------------------------------------------------------
# Read
# ------------------------------------------------------------

my $img = read_bids($file);


# ------------------------------------------------------------
# Dimensions
# ------------------------------------------------------------

is_deeply(
    [ $img->dims ],
    [ 10, 20, 30 ],
    'dimensions preserved'
);


# ------------------------------------------------------------
# pixdim
# ------------------------------------------------------------

my $pixdim =
    $img->hdr->{_nifti_header}->{pixdim};

ok(
    defined $pixdim,
    'pixdim exists'
);

is(
    scalar(@$pixdim),
    8,
    'pixdim has 8 elements'
);


ok(
    abs($pixdim->[1] - 1.0) < 1e-6,
    'voxel size X = 1.0 mm'
);

ok(
    abs($pixdim->[2] - 1.0) < 1e-6,
    'voxel size Y = 1.0 mm'
);

ok(
    abs($pixdim->[3] - 1.2) < 1e-6,
    'voxel size Z = 1.2 mm'
);


# ------------------------------------------------------------
# BIDS / NIfTI metadata
# ------------------------------------------------------------

my $nhdr =
    $img->hdr->{_nifti_header};

is(
    $nhdr->{datatype},
    16,
    'datatype is float32'
);


done_testing;
