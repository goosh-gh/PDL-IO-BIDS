# PDL::IO::BIDS

BIDS-aware NIfTI-1 image I/O for Perl Data Language (PDL).

`PDL::IO::BIDS` reads a NIfTI-1 image and, when available, its BIDS JSON sidecar, returning a PDL object containing both image data and metadata.

## Purpose

Given a BIDS-style image:

```text
sub-01/
└── anat/
    ├── sub-01_T1w.nii
    └── sub-01_T1w.json
```

use:

```perl
use PDL;
use PDL::IO::BIDS qw(read_bids);

my $img = read_bids("sub-01/anat/sub-01_T1w.nii");
my $hdr = $img->gethdr;

print $hdr->{Modality}, "\n";
print $hdr->{RepetitionTime}, "\n";
```

If a JSON sidecar exists, its values are imported into the PDL header. Nested JSON objects and arrays are retained as Perl data structures.

## Relationship to PDL::IO::NifTI

The distinction is intentional:

- **`PDL::IO::NifTI`** deals primarily with the NIfTI file format.
- **`PDL::IO::BIDS`** deals with a BIDS-aware image: NIfTI image + BIDS JSON sidecar + BIDS-related file metadata.

Conceptually:

```text
PDL::IO::NifTI
    NIfTI image
        │
        ├── dimensions
        ├── datatype
        ├── voxel sizes
        ├── scaling
        ├── qform / sform
        └── affine
             │
             + BIDS JSON sidecar
             │
             ▼
        PDL::IO::BIDS
```

The module is therefore deliberately named `PDL::IO::BIDS`, rather than `PDL::IO::NifTI_BIDS`. BIDS is broader than MRI/NIfTI and can also describe EEG, MEG, iEEG, PET, and other data types; the general name leaves room for future extensions.

## Current functionality

The current implementation supports:

- NIfTI-1 `.nii`
- gzip-compressed NIfTI-1 `.nii.gz`
- little-endian and big-endian NIfTI-1 headers
- dimensions and 4-D images
- datatypes:
  - uint8 (2)
  - int16 (4)
  - int32 (8)
  - float32 (16)
  - float64 (64)
- `pixdim`, `vox_offset`
- `scl_slope` / `scl_inter`
- qform and sform metadata
- affine and inverse-affine transformations
- voxel/world coordinate conversion
- voxel bounds checking
- integer voxel indexing
- voxel value access
- scaled voxel value access
- world-coordinate sampling
- trilinear interpolation
- BIDS JSON sidecar loading
- nested JSON values and arrays
- BIDS-related file metadata

## Header metadata

Important NIfTI fields are stored in the PDL header:

```perl
my $hdr = $img->gethdr;

$hdr->{sizeof_hdr}
$hdr->{dim}
$hdr->{_nii_dims}
$hdr->{datatype}
$hdr->{bitpix}
$hdr->{pixdim}
$hdr->{vox_offset}
$hdr->{scl_slope}
$hdr->{scl_inter}
$hdr->{qform_code}
$hdr->{sform_code}
$hdr->{quatern_b}
$hdr->{quatern_c}
$hdr->{quatern_d}
$hdr->{qoffset_x}
$hdr->{qoffset_y}
$hdr->{qoffset_z}
$hdr->{srow_x}
$hdr->{srow_y}
$hdr->{srow_z}
```

`_nii_dims` contains the actual image dimensions used for the PDL image.

### BIDS JSON metadata

JSON keys are made directly available:

```perl
$hdr->{Modality}
$hdr->{MagneticFieldStrength}
$hdr->{RepetitionTime}
$hdr->{EchoTime}
```

Nested values remain nested:

```perl
$hdr->{TestNested}->{Sequence}
$hdr->{TestNested}->{Version}
```

The sidecar path is stored as:

```perl
$hdr->{_bids_json}
```

The exact input image path and its basename are stored separately:

```perl
$hdr->{_bids_file}
$hdr->{_bids_basename}
```

`_bids_file` is the exact path supplied to `read_bids()`. `_bids_basename` contains only the filename.

A NIfTI file can also be read when its JSON sidecar is absent.

## Coordinate and voxel operations

The module provides operations including:

```perl
voxel_in_bounds($img, $x, $y, $z)
voxel_index($img, $x, $y, $z)
voxel_value($img, $x, $y, $z)
voxel_value_at($img, $x, $y, $z, $t)
```

Continuous coordinates use the half-open image range:

```text
0 <= x < nx
0 <= y < ny
0 <= z < nz
```

Thus, for a `10 x 20 x 30` image:

```perl
voxel_in_bounds($img, 9.9, 19.9, 29.9)     # inside
voxel_in_bounds($img, 10.0, 19.9, 29.9)    # outside
```

`voxel_index()` uses nearest-integer rounding, with half values rounded away from zero.

## Affine transformations

When qform/sform information is available, the module can construct voxel/world affine transformations and their inverse. The test suite covers both sform- and qform-derived affine transformations.

## Scaling

NIfTI scaling follows:

```text
true_value = stored_value * scl_slope + scl_inter
```

The NIfTI convention in which a zero `scl_slope` means no scaling is also handled.

## Installation

From the source tree:

```bash
perl Makefile.PL
make
make test
sudo make install
```

For a MacPorts Perl installation, for example:

```bash
/opt/local/bin/perl5.42 Makefile.PL
make
make test
sudo make install
```

Use the Perl executable appropriate for your environment.

## Dependencies

The module requires Perl and PDL, plus the standard/library modules declared by the distribution.

## Testing

The distribution currently contains 22 test files and 283 tests covering:

- NIfTI reading
- datatype handling
- dimensions
- scaling
- voxel size
- qform/sform
- affine transformations
- inverse transformations
- bounds
- voxel indexing and values
- 4-D images
- world-coordinate sampling
- trilinear interpolation
- BIDS JSON sidecars

Run:

```bash
make test
```

A successful run ends with:

```text
All tests successful.
Files=22, Tests=283
Result: PASS
```

The BIDS-specific tests are in:

```text
t/22_bids_json.t
```

## Example

```perl
use strict;
use warnings;

use PDL;
use PDL::IO::BIDS qw(read_bids);

my $img = read_bids("sub-01/anat/sub-01_T1w.nii");
my $hdr = $img->gethdr;

print "Dimensions: ", join(" x ", @{ $hdr->{_nii_dims} }), "\n";

print "Modality: $hdr->{Modality}\n"
    if exists $hdr->{Modality};

print "Field strength: $hdr->{MagneticFieldStrength} T\n"
    if exists $hdr->{MagneticFieldStrength};

print "Voxel (0,0,0): ", $img->at(0, 0, 0), "\n";
```

## Design philosophy

The central design principle is:

> **Keep NIfTI image information and BIDS metadata together in the PDL object.**

This is useful for neuroimaging analysis in PDL, where image data and acquisition metadata often need to travel together through an analysis pipeline.

The module is intentionally lightweight. It does not attempt to be a complete BIDS dataset manager; its current focus is a PDL-native interface to BIDS-aware NIfTI images.

## Status

This project is under active development.

The current implementation focuses on **NIfTI-1 images and BIDS JSON sidecars**. The API may evolve as additional BIDS functionality and compatibility with existing PDL I/O modules are added.

Please run the test suite in the target Perl/PDL environment before using a new version in a production analysis pipeline.

## License

See the `LICENSE` file in this distribution.

## Author

Goosh

## Repository

https://github.com/goosh-gh/PDL-IO-BIDS
