use strict;
use warnings;

use ExtUtils::MakeMaker;
use PDL::Core::Dev;

# register the functions for help and apropos of the PDL shell (PDL 2.105 or later)
{
    package MY;
    sub postamble { PDL::Core::Dev->can('pdldoc_add') ? PDL::Core::Dev::pdldoc_add() : '' }
}

WriteMakefile(
    NAME         => 'PDL::IO::BIDS',
    VERSION_FROM => 'lib/PDL/IO/BIDS.pm',

    CONFIGURE_REQUIRES => {
        'ExtUtils::MakeMaker' => 0,
        'PDL'                 => 0,
    },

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
    AUTHOR   => 'goosh_cpan <goosh@cpan.org>',

    META_MERGE => {
        'meta-spec' => { version => 2 },
        resources   => {
            repository => {
                type => 'git',
                url  => 'https://github.com/goosh-gh/PDL-IO-BIDS.git',
                web  => 'https://github.com/goosh-gh/PDL-IO-BIDS',
            },
            bugtracker => { web => 'https://github.com/goosh-gh/PDL-IO-BIDS/issues' },
        },
    },

    MIN_PERL_VERSION => '5.20.0',

    clean => {
        FILES => 't/data/*.nii t/data/*.nii.gz',
    },
);
