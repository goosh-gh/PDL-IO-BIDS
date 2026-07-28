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
    'test_4d.nii'
);


# ------------------------------------------------------------
# Create 4-D test data
#
# X = 4
# Y = 5
# Z = 6
# T = 7
# ------------------------------------------------------------

my $nii = PDL::IO::Nifti->new;

my $data = sequence(
    float,
    4, 5, 6, 7
);

is_deeply(
    [ $data->dims ],
    [ 4, 5, 6, 7 ],
    'test data are 4-D'
);

is(
    $data->nelem,
    4 * 5 * 6 * 7,
    'number of elements is correct'
);


$nii->img($data);
$nii->write_nii($file);


# ------------------------------------------------------------
# Read through PDL::IO::BIDS
# ------------------------------------------------------------

my $img = read_bids($file);


is_deeply(
    [ $img->dims ],
    [ 4, 5, 6, 7 ],
    '4-D dimensions are preserved'
);

is(
    $img->nelem,
    4 * 5 * 6 * 7,
    'number of voxels is preserved'
);


# ------------------------------------------------------------
# Check several voxel/time-point values
# ------------------------------------------------------------

is(
    $img->at(0, 0, 0, 0),
    0,
    'first voxel/time point'
);


is(
    $img->at(3, 4, 5, 6),
    4 * 5 * 6 * 7 - 1,
    'last voxel/time point'
);


# ------------------------------------------------------------
# BIDS module metadata
# ------------------------------------------------------------

is_deeply(
    $img->hdr->{_nii_dims},
    [ 4, 5, 6, 7 ],
    '_nii_dims are correct'
);


done_testing;
