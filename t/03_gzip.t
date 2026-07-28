use strict;
use warnings;

use Test::More;

use FindBin qw($Bin);
use File::Spec;

use PDL;
use PDL::IO::Nifti;
use PDL::IO::BIDS qw(read_bids);


my $nii_file = File::Spec->catfile(
    $Bin,
    'data',
    'test_gzip.nii'
);

my $gz_file = "$nii_file.gz";


# ------------------------------------------------------------
# Create NIfTI
# ------------------------------------------------------------

my $nii = PDL::IO::Nifti->new;

$nii->img(
    sequence(float, 3, 4, 5)
);

$nii->write_nii($nii_file);

ok(
    -f $nii_file,
    'NIfTI created'
);


# ------------------------------------------------------------
# Create .nii.gz
# ------------------------------------------------------------

open my $gzip, '-|', 'gzip', '-c', '--', $nii_file
    or die "Cannot start gzip: $!";

open my $out, '>:raw', $gz_file
    or die "Cannot create $gz_file: $!";

binmode($gzip);

while (1) {

    my $buffer;

    my $n = sysread(
        $gzip,
        $buffer,
        1024 * 1024
    );

    last unless $n;

    print {$out} $buffer
        or die "Cannot write $gz_file: $!";
}

close $gzip;

my $gzip_status = $?;

close $out
    or die "Cannot close $gz_file: $!";

die "gzip failed\n"
    if $gzip_status != 0;


ok(
    -f $gz_file,
    '.nii.gz created'
);


# ------------------------------------------------------------
# Read .nii.gz through PDL::IO::BIDS
# ------------------------------------------------------------

my $img = read_bids($gz_file);

is_deeply(
    [ $img->dims ],
    [ 3, 4, 5 ],
    '.nii.gz dimensions are correct'
);

is(
    $img->at(2, 3, 4),
    59,
    '.nii.gz data are correct'
);


done_testing;
