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
    'test_T1w.nii'
);


# ------------------------------------------------------------
# Create test NIfTI
# ------------------------------------------------------------

my $nii = PDL::IO::Nifti->new;

my $data = sequence(
    float,
    4, 5, 6
);

$nii->img($data);

$nii->write_nii($file);

ok(-f $file, 'test NIfTI was created');


# ------------------------------------------------------------
# Read through PDL::IO::BIDS
# ------------------------------------------------------------

my $img = read_bids($file);

ok(
    ref($img),
    'read_bids() returned a PDL'
);

is_deeply(
    [ $img->dims ],
    [ 4, 5, 6 ],
    'dimensions are correct'
);

is(
    $img->at(0, 0, 0),
    0,
    'first voxel is correct'
);

is(
    $img->at(3, 4, 5),
    119,
    'last voxel is correct'
);


ok(
    exists $img->hdr->{_bids_file},
    '_bids_file exists'
);

is(
    $img->hdr->{_bids_file},
    $file,
    '_bids_file is correct'
);


done_testing;
