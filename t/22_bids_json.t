use strict;
use warnings;

use Test::More;

use FindBin qw($Bin);
use File::Spec;

use PDL;
use PDL::IO::BIDS qw(read_bids);


# ============================================================
# Create a minimal NIfTI-1 file.
#
# Dimensions:
#
#     2 x 2 x 2
#
# datatype:
#
#     FLOAT32
# ============================================================

sub make_nifti {

    my ($file) = @_;

    my $header = "\0" x 348;

    # sizeof_hdr
    substr($header, 0, 4) =
        pack('V', 348);

    # dim
    my @dim = (
        3,
        2,
        2,
        2,
        1,
        1,
        1,
        1,
    );

    substr($header, 40, 16) =
        pack('s<8', @dim);

    # datatype = FLOAT32
    substr($header, 70, 2) =
        pack('s<', 16);

    # bitpix = 32
    substr($header, 72, 2) =
        pack('s<', 32);

    # pixdim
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

    # vox_offset
    substr($header, 108, 4) =
        pack('f<', 352);

    # no scaling
    substr($header, 112, 4) =
        pack('f<', 0);

    substr($header, 116, 4) =
        pack('f<', 0);

    # magic
    substr($header, 344, 4) =
        "n+1\0";

    # data
    my @values = (1 .. 8);

    open my $fh, '>:raw', $file
        or die "Cannot create $file: $!";

    print {$fh} $header;

    # 348 -> 352
    print {$fh} "\0\0\0\0";

    print {$fh} pack('f<*', @values);

    close $fh
        or die "Cannot close $file: $!";
}


# ============================================================
# Test 1
#
# Plain .nii + .json
# ============================================================


my $nii = File::Spec->catfile(
    $Bin,
    'data',
    'sub-01_T1w.nii'
);


my $json = File::Spec->catfile(
    $Bin,
    'data',
    'sub-01_T1w.json'
);

make_nifti($nii);


# ------------------------------------------------------------
# BIDS sidecar JSON
# ------------------------------------------------------------

open my $jfh, '>:encoding(UTF-8)', $json
    or die "Cannot create $json: $!";

print {$jfh} <<'JSON';
{
    "Modality": "MR",
    "MagneticFieldStrength": 3,
    "Manufacturer": "Test Scanner",
    "RepetitionTime": 2.0,
    "EchoTime": 0.003,
    "FlipAngle": 9,
    "SliceThickness": 1.0,
    "ImageType": ["ORIGINAL", "PRIMARY", "MPR"],
    "TestNested": {
        "Sequence": "MPRAGE",
        "Version": 1
    }
}
JSON

close $jfh
    or die "Cannot close $json: $!";


# ------------------------------------------------------------
# Read
# ------------------------------------------------------------

my $img = read_bids($nii);


# ============================================================
# JSON scalar values
# ============================================================

my $hdr = $img->gethdr;

is(
    $hdr->{Modality},
    'MR',
    'JSON string imported'
);

is(
    $hdr->{MagneticFieldStrength},
    3,
    'JSON integer imported'
);

is(
    $hdr->{Manufacturer},
    'Test Scanner',
    'JSON manufacturer imported'
);

is(
    $hdr->{RepetitionTime},
    2.0,
    'JSON floating-point value imported'
);

is(
    $hdr->{EchoTime},
    0.003,
    'JSON small floating-point value imported'
);

is(
    $hdr->{FlipAngle},
    9,
    'JSON FlipAngle imported'
);


# ============================================================
# JSON array
# ============================================================

is_deeply(
    $hdr->{ImageType},
    [
        'ORIGINAL',
        'PRIMARY',
        'MPR'
    ],
    'JSON array imported'
);


# ============================================================
# JSON nested object
# ============================================================

is(
    $hdr->{TestNested}->{Sequence},
    'MPRAGE',
    'nested JSON value imported'
);

is(
    $hdr->{TestNested}->{Version},
    1,
    'nested JSON integer imported'
);


# ============================================================
# PDL-specific metadata
# ============================================================

is(
    $hdr->{_bids_file},
    $nii,
    '_bids_file is set'
);


is_deeply(
    $hdr->{_nii_dims},
    [2, 2, 2],
    '_nii_dims is set'
);


# ============================================================
# Test 2
#
# JSON does not exist.
#
# read_bids() should still succeed.
# ============================================================

my $nii_no_json = File::Spec->catfile(
    $Bin,
    'data',
    'sub-02_T1w.nii'
);

my $json_no_json = File::Spec->catfile(
    $Bin,
    'data',
    'sub-02_T1w.json'
);

make_nifti($nii_no_json);

unlink $json_no_json if -e $json_no_json;


my $img_no_json;

my $error = '';

{
    local $@;

    eval {
        $img_no_json = read_bids($nii_no_json);
    };

    $error = $@;
}


ok(
    !$error,
    'NIfTI without JSON sidecar can be read'
);


ok(
    defined($img_no_json),
    'image exists without JSON sidecar'
);


my $hdr_no_json = $img_no_json->gethdr;

is(
    $hdr_no_json->{_bids_file},
    $nii_no_json,
    '_bids_file exists without JSON'
);


is_deeply(
    $hdr_no_json->{_nii_dims},
    [2, 2, 2],
    '_nii_dims exists without JSON'
);


# ============================================================
# Test 3
#
# Malformed JSON should fail.
# ============================================================

my $nii_bad = File::Spec->catfile(
    $Bin,
    'data',
    'sub-03_T1w.nii'
);

my $json_bad = File::Spec->catfile(
    $Bin,
    'data',
    'sub-03_T1w.json'
);

make_nifti($nii_bad);


open my $badfh, '>:encoding(UTF-8)', $json_bad
    or die "Cannot create $json_bad: $!";

print {$badfh} <<'JSON';
{
    "Modality": "MR",
    "RepetitionTime": 2.0,
    THIS_IS_NOT_VALID_JSON
}
JSON

close $badfh
    or die "Cannot close $json_bad: $!";


$error = '';

{
    local $@;

    eval {
        read_bids($nii_bad);
    };

    $error = $@;
}


ok(
    length($error),
    'malformed JSON is rejected'
);


done_testing;
