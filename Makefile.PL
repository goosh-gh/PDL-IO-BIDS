use strict;
use warnings;

use ExtUtils::MakeMaker;

WriteMakefile(
    NAME         => 'PDL::IO::BIDS',
    VERSION_FROM => 'lib/PDL/IO/BIDS.pm',

    PREREQ_PM => {
        'PDL'            => 0,
        'PDL::IO::Nifti' => 0.73,
        'JSON::PP'       => 0,
        'File::Temp'     => 0,
    },

    TEST_REQUIRES => {
        'Test::More' => 0,
    },

    ABSTRACT => 'Read BIDS NIfTI images and JSON sidecars into PDL',
    AUTHOR   => 'goosh-gh',

    MIN_PERL_VERSION => '5.20.0',

    clean => {
        FILES => 't/data/*.nii t/data/*.nii.gz',
    },
);
