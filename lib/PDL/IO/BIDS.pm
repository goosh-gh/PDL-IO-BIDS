package PDL::IO::BIDS;

use strict;
use warnings;
use Exporter 'import';

use PDL;
use JSON::PP qw(decode_json);
use File::Basename qw(basename);

our $VERSION = '0.02';

our @EXPORT_OK = qw(
    read_bids
    affine
    voxel_to_world
    world_to_voxel
    voxel_in_bounds
    voxel_index
    voxel_value
    voxel_value_at
    value_at_world
    value_at_world_linear
);

# ----------------------------------------------------------------------
# Internal helpers
# ----------------------------------------------------------------------

sub _header {
    my ($img) = @_;
    my $h = $img->gethdr;
    die "PDL::IO::BIDS: image has no header\n" unless $h;
    return $h;
}

sub _coords {
    my ($name, @args) = @_;

    # Accept either:
    #   func($img, [$x,$y,$z])
    # or
    #   func($img, $x,$y,$z)
    #
    # This makes the public API tolerant without changing existing tests.

    if (@args == 1 && ref($args[0]) eq 'ARRAY') {
        my @c = @{ $args[0] };
        die "$name(): coordinate must have 3 elements\n"
            unless @c == 3;
        return @c;
    }

    die "$name(): expected x,y,z or [x,y,z]\n"
        unless @args == 3;

    return @args;
}

sub _coords4 {
    my ($name, @args) = @_;

    if (@args == 1 && ref($args[0]) eq 'ARRAY') {
        my @c = @{ $args[0] };
        die "$name(): coordinate must have 4 elements\n"
            unless @c == 4;
        return @c;
    }

    die "$name(): expected x,y,z,t or [x,y,z,t]\n"
        unless @args == 4;

    return @args;
}

sub _is_integer {
    my ($x) = @_;
    return defined($x) && $x == int($x);
}

sub _dims3 {
    my ($img) = @_;

    my @d = $img->dims;

    die "PDL::IO::BIDS: image has fewer than 3 dimensions\n"
        unless @d >= 3;

    return @d[0..2];
}

sub _set_matrix_element {
    my ($m, $i, $j, $value) = @_;
    $m->set($i, $j, $value);
}

# ----------------------------------------------------------------------
# NIfTI-1 reader
# ----------------------------------------------------------------------

sub read_bids {
    my ($file_path) = @_;

    die "read_bids(): file path is required\n"
        unless defined $file_path;

    die "File not found: $file_path\n"
        unless -e $file_path;

    my $fh;

    if ($file_path =~ /\.gz$/i) {
        open $fh, '-|', 'gzip', '-dc', $file_path
            or die "gzip failed for '$file_path': $!\n";
    }
    else {
        open $fh, '<', $file_path
            or die "Cannot open '$file_path': $!\n";
    }

    binmode($fh);

    my $header;
    my $nread = read($fh, $header, 348);

    die "Failed to read NIfTI header from '$file_path'\n"
        unless defined($nread) && $nread == 348;

    # sizeof_hdr is 348 in either endian.
    my $sizeof_le = unpack('V', substr($header, 0, 4));
    my $sizeof_be = unpack('N', substr($header, 0, 4));

    my $need_swap;

    if ($sizeof_le == 348) {
        $need_swap = 0;
    }
    elsif ($sizeof_be == 348) {
        $need_swap = 1;
    }
    else {
        die "Not a valid NIfTI-1 header: sizeof_hdr is neither 348 "
          . "little- nor big-endian\n";
    }

    my $s16 = $need_swap ? 's>' : 's<';
    my $u16 = $need_swap ? 'n'  : 'v';
    my $f32 = $need_swap ? 'f>' : 'f<';

    # dim[0..7]
    my @dim = unpack($s16 . '8', substr($header, 40, 16));

    my $ndim = $dim[0];

    die "Invalid NIfTI dimension count: $ndim\n"
        if $ndim < 1 || $ndim > 7;

    my @dims = @dim[1 .. $ndim];

    for my $d (@dims) {
        die "Invalid NIfTI dimension: $d\n"
            if $d < 1;
    }

    my $datatype = unpack($s16, substr($header, 70, 2));
    my $bitpix   = unpack($s16, substr($header, 72, 2));

    my @pixdim = unpack($f32 . '8', substr($header, 76, 32));

    my $vox_offset = unpack($f32, substr($header, 108, 4));

    # NIfTI scaling.
    my $scl_slope = unpack($f32, substr($header, 112, 4));
    my $scl_inter = unpack($f32, substr($header, 116, 4));

    # NIfTI qform/sform.
    my $qform_code = unpack($s16, substr($header, 252, 2));
    my $sform_code = unpack($s16, substr($header, 254, 2));

    my ($quatern_b, $quatern_c, $quatern_d)
        = unpack($f32 . '3', substr($header, 256, 12));

    my ($qoffset_x, $qoffset_y, $qoffset_z)
        = unpack($f32 . '3', substr($header, 268, 12));

    my @srow_x = unpack($f32 . '4', substr($header, 280, 16));
    my @srow_y = unpack($f32 . '4', substr($header, 296, 16));
    my @srow_z = unpack($f32 . '4', substr($header, 312, 16));

    # ------------------------------------------------------------------
    # Read image payload
    # ------------------------------------------------------------------

    my $skip = int($vox_offset) - 348;

    if ($skip > 0) {
        my $dummy = '';
        my $left = $skip;

        while ($left > 0) {
            my $chunk = '';
            my $got = read($fh, $chunk, $left > 65536 ? 65536 : $left);

            die "Unexpected EOF before image data\n"
                unless defined($got) && $got > 0;

            $left -= $got;
        }
    }

    local $/;
    my $raw = <$fh>;

    close($fh);

    $raw = '' unless defined $raw;

    # datatype -> PDL type and unpack format.
    #
    # NIfTI-1:
    #   2  = uint8
    #   4  = int16
    #   8  = int32
    #   16 = float32
    #   64 = float64
    #
    my ($type, $unpack_code);

    if ($datatype == 2) {
        $type = byte;
        $unpack_code = 'C*';
    }
    elsif ($datatype == 4) {
        $type = short;
        $unpack_code = $need_swap ? 's>*' : 's<*';
    }
    elsif ($datatype == 8) {
        $type = long;
        $unpack_code = $need_swap ? 'l>*' : 'l<*';
    }
    elsif ($datatype == 16) {
        $type = float;
        $unpack_code = $need_swap ? 'f>*' : 'f<*';
    }
    elsif ($datatype == 64) {
        $type = double;
        $unpack_code = $need_swap ? 'd>*' : 'd<*';
    }
    else {
        die "Unsupported NIfTI datatype: $datatype "
          . "(bitpix=$bitpix)\n";
    }

    my @values = unpack($unpack_code, $raw);

    my $expected_nelem = 1;
    $expected_nelem *= $_ for @dims;

    if (@values < $expected_nelem) {
        die "NIfTI image data is truncated: got "
          . scalar(@values)
          . " values, expected $expected_nelem\n";
    }

    if (@values > $expected_nelem) {
        splice(@values, $expected_nelem);
    }

    my $pdl = pdl($type, \@values);

    $pdl = $pdl->reshape(@dims);

    # ------------------------------------------------------------------
    # Header
    # ------------------------------------------------------------------

    my %hdr;

    $hdr{sizeof_hdr} = 348;
    $hdr{dim}        = \@dim;
    $hdr{_nii_dims}  = \@dims;

    $hdr{datatype} = $datatype;
    $hdr{bitpix}   = $bitpix;

    $hdr{pixdim} = \@pixdim;

    $hdr{vox_offset} = $vox_offset;

    $hdr{scl_slope} = $scl_slope;
    $hdr{scl_inter} = $scl_inter;

    $hdr{qform_code} = $qform_code;
    $hdr{sform_code} = $sform_code;

    $hdr{quatern_b} = $quatern_b;
    $hdr{quatern_c} = $quatern_c;
    $hdr{quatern_d} = $quatern_d;

    $hdr{qoffset_x} = $qoffset_x;
    $hdr{qoffset_y} = $qoffset_y;
    $hdr{qoffset_z} = $qoffset_z;

    $hdr{srow_x} = \@srow_x;
    $hdr{srow_y} = \@srow_y;
    $hdr{srow_z} = \@srow_z;

    # Keep the complete NIfTI-1 header metadata together.
    # The flat fields above are retained for backward compatibility.
    $hdr{_nifti_header} = {
        sizeof_hdr  => 348,
        dim         => \@dim,
        _nii_dims   => \@dims,

        datatype    => $datatype,
        bitpix      => $bitpix,

        pixdim      => \@pixdim,
        vox_offset  => $vox_offset,

        scl_slope   => $scl_slope,
        scl_inter   => $scl_inter,

        qform_code  => $qform_code,
        sform_code  => $sform_code,

        quatern_b   => $quatern_b,
        quatern_c   => $quatern_c,
        quatern_d   => $quatern_d,

        qoffset_x   => $qoffset_x,
        qoffset_y   => $qoffset_y,
        qoffset_z   => $qoffset_z,

        srow_x      => \@srow_x,
        srow_y      => \@srow_y,
        srow_z      => \@srow_z,
    };


    # ------------------------------------------------------------------
    # BIDS JSON sidecar
    # ------------------------------------------------------------------

    my $json_path;

    if ($file_path =~ /\.nii\.gz$/i) {
        ($json_path = $file_path) =~ s/\.nii\.gz$/.json/i;
    }
    elsif ($file_path =~ /\.nii$/i) {
        ($json_path = $file_path) =~ s/\.nii$/.json/i;
    }

    if (defined($json_path) && -f $json_path) {

        open my $jfh, '<', $json_path
            or die "Cannot open JSON '$json_path': $!\n";

        local $/;
        my $json_text = <$jfh>;

        close($jfh);

        my $json_data = decode_json($json_text);

        die "BIDS JSON must contain an object at '$json_path'\n"
            unless ref($json_data) eq 'HASH';

        # JSON keys are deliberately placed directly into the PDL
        # header. This makes:
        #
        #   $img->hdr->{Modality}
        #
        # work naturally.

        # Keep BIDS metadata both as a nested hash and as
        # top-level keys for compatibility.
        $hdr{_bids} = $json_data;
        @hdr{keys %$json_data} = values %$json_data;
        $hdr{_bids_json} = $json_path;

    }

    # Canonical meaning: exact input file path.
    #
    # Keep basename separately because it is useful and unambiguous.
    $hdr{_bids_file}     = $file_path;
    $hdr{_bids_basename} = basename($file_path);
    $pdl->sethdr(\%hdr);

    # ------------------------------------------------------------------
    # Apply NIfTI scl_slope / scl_inter.
    #
    # NIfTI specifies:
    #
    #   true_value = stored_value * scl_slope + scl_inter
    #
    # However scl_slope == 0 means "no scaling", not multiplication by
    # zero. This is important and is explicitly tested.
    # ------------------------------------------------------------------

    if (defined($scl_slope) && $scl_slope != 0) {
        $pdl = $pdl * $scl_slope;

        if (defined($scl_inter) && $scl_inter != 0) {
            $pdl = $pdl + $scl_inter;
        }
    }

    # Restore header after arithmetic operations.
    $pdl->sethdr(\%hdr);

    return $pdl;
}

# ----------------------------------------------------------------------
# Affine
# ----------------------------------------------------------------------

sub _qform_affine {
    my ($img) = @_;

    my $h = _header($img);

    my $b = 0 + ($h->{quatern_b} // 0);
    my $c = 0 + ($h->{quatern_c} // 0);
    my $d = 0 + ($h->{quatern_d} // 0);

    my $a_sq = 1 - ($b*$b + $c*$c + $d*$d);

    # Numerical safety.
    $a_sq = 0 if $a_sq < 0 && $a_sq > -1e-7;

    my $a = sqrt($a_sq);

    my @pixdim = @{ $h->{pixdim} || [] };

    my $dx = defined($pixdim[1]) && $pixdim[1] != 0
        ? abs($pixdim[1]) : 1;

    my $dy = defined($pixdim[2]) && $pixdim[2] != 0
        ? abs($pixdim[2]) : 1;

    my $dz = defined($pixdim[3]) && $pixdim[3] != 0
        ? abs($pixdim[3]) : 1;

    my $qfac = defined($pixdim[0]) && $pixdim[0] < 0
        ? -1 : 1;

    # Rotation matrix from NIfTI quaternion.
    my $r11 = $a*$a + $b*$b - $c*$c - $d*$d;
    my $r12 = 2*($b*$c - $a*$d);
    my $r13 = 2*($b*$d + $a*$c);

    my $r21 = 2*($b*$c + $a*$d);
    my $r22 = $a*$a + $c*$c - $b*$b - $d*$d;
    my $r23 = 2*($c*$d - $a*$b);

    my $r31 = 2*($b*$d - $a*$c);
    my $r32 = 2*($c*$d + $a*$b);
    my $r33 = $a*$a + $d*$d - $b*$b - $c*$c;

    # IMPORTANT:
    # PDL dim 0 is the fastest dimension. We therefore construct the
    # matrix explicitly by set(), rather than pdl([[...]]).
    my $A = zeroes(double, 4, 4);

    $A->set(0,0, $r11 * $dx);
    $A->set(1,0, $r12 * $dy);
    $A->set(2,0, $r13 * $dz * $qfac);
    $A->set(3,0, $h->{qoffset_x} // 0);

    $A->set(0,1, $r21 * $dx);
    $A->set(1,1, $r22 * $dy);
    $A->set(2,1, $r23 * $dz * $qfac);
    $A->set(3,1, $h->{qoffset_y} // 0);

    $A->set(0,2, $r31 * $dx);
    $A->set(1,2, $r32 * $dy);
    $A->set(2,2, $r33 * $dz * $qfac);
    $A->set(3,2, $h->{qoffset_z} // 0);

    $A->set(0,3, 0);
    $A->set(1,3, 0);
    $A->set(2,3, 0);
    $A->set(3,3, 1);

    return $A;
}

sub affine {
    my ($img) = @_;

    my $h = _header($img);

    # NIfTI convention:
    # sform is the general affine transformation.
    if (($h->{sform_code} // 0) > 0) {

        my $A = zeroes(double, 4, 4);

        my @x = @{ $h->{srow_x} };
        my @y = @{ $h->{srow_y} };
        my @z = @{ $h->{srow_z} };

        # Explicit set() avoids the PDL nested-array trap.
        $A->set(0,0, $x[0]);
        $A->set(1,0, $x[1]);
        $A->set(2,0, $x[2]);
        $A->set(3,0, $x[3]);

        $A->set(0,1, $y[0]);
        $A->set(1,1, $y[1]);
        $A->set(2,1, $y[2]);
        $A->set(3,1, $y[3]);

        $A->set(0,2, $z[0]);
        $A->set(1,2, $z[1]);
        $A->set(2,2, $z[2]);
        $A->set(3,2, $z[3]);

        $A->set(0,3, 0);
        $A->set(1,3, 0);
        $A->set(2,3, 0);
        $A->set(3,3, 1);

        return $A;
    }

    if (($h->{qform_code} // 0) > 0) {
        return _qform_affine($img);
    }

    # No qform/sform: NIfTI Method 1.
    my @pixdim = @{ $h->{pixdim} || [] };

    my $dx = defined($pixdim[1]) ? $pixdim[1] : 1;
    my $dy = defined($pixdim[2]) ? $pixdim[2] : 1;
    my $dz = defined($pixdim[3]) ? $pixdim[3] : 1;

    my $A = zeroes(double, 4, 4);

    $A->set(0,0, $dx);
    $A->set(1,1, $dy);
    $A->set(2,2, $dz);
    $A->set(3,3, 1);

    return $A;
}

# ----------------------------------------------------------------------
# Affine application without matmult
#
# This deliberately avoids PDL matmult because a 4x4 PDL matrix and
# a 4x1 PDL vector do not behave like a conventional Perl linear algebra
# matrix/vector pair unless dimensions are arranged very carefully.
# ----------------------------------------------------------------------

sub voxel_to_world {
    my ($img, @args) = @_;

    my ($i, $j, $k) = _coords('voxel_to_world', @args);

    my $A = affine($img);

    my $x =
          $A->at(0,0) * $i
        + $A->at(1,0) * $j
        + $A->at(2,0) * $k
        + $A->at(3,0);

    my $y =
          $A->at(0,1) * $i
        + $A->at(1,1) * $j
        + $A->at(2,1) * $k
        + $A->at(3,1);

    my $z =
          $A->at(0,2) * $i
        + $A->at(1,2) * $j
        + $A->at(2,2) * $k
        + $A->at(3,2);

    return pdl(double, [$x, $y, $z]);
}

sub _inverse3x3 {
    my ($A) = @_;

    my $a = $A->at(0,0);
    my $b = $A->at(1,0);
    my $c = $A->at(2,0);

    my $d = $A->at(0,1);
    my $e = $A->at(1,1);
    my $f = $A->at(2,1);

    my $g = $A->at(0,2);
    my $h = $A->at(1,2);
    my $i = $A->at(2,2);

    my $det =
          $a * ($e*$i - $f*$h)
        - $b * ($d*$i - $f*$g)
        + $c * ($d*$h - $e*$g);

    die "Affine transformation is singular\n"
        if abs($det) < 1e-12;

    my $I = zeroes(double, 3, 3);

    $I->set(0,0,  ($e*$i - $f*$h) / $det);
    $I->set(1,0, -($b*$i - $c*$h) / $det);
    $I->set(2,0,  ($b*$f - $c*$e) / $det);

    $I->set(0,1, -($d*$i - $f*$g) / $det);
    $I->set(1,1,  ($a*$i - $c*$g) / $det);
    $I->set(2,1, -($a*$f - $c*$d) / $det);

    $I->set(0,2,  ($d*$h - $e*$g) / $det);
    $I->set(1,2, -($a*$h - $b*$g) / $det);
    $I->set(2,2,  ($a*$e - $b*$d) / $det);

    return $I;
}

sub world_to_voxel {
    my ($img, @args) = @_;

    my ($x, $y, $z) = _coords('world_to_voxel', @args);

    my $A = affine($img);

    # Subtract translation first.
    my $tx = $x - $A->at(3,0);
    my $ty = $y - $A->at(3,1);
    my $tz = $z - $A->at(3,2);

    my $R = zeroes(double, 3, 3);

    $R->set(0,0, $A->at(0,0));
    $R->set(1,0, $A->at(1,0));
    $R->set(2,0, $A->at(2,0));

    $R->set(0,1, $A->at(0,1));
    $R->set(1,1, $A->at(1,1));
    $R->set(2,1, $A->at(2,1));

    $R->set(0,2, $A->at(0,2));
    $R->set(1,2, $A->at(1,2));
    $R->set(2,2, $A->at(2,2));

    my $I = _inverse3x3($R);

    my $i =
          $I->at(0,0) * $tx
        + $I->at(1,0) * $ty
        + $I->at(2,0) * $tz;

    my $j =
          $I->at(0,1) * $tx
        + $I->at(1,1) * $ty
        + $I->at(2,1) * $tz;

    my $k =
          $I->at(0,2) * $tx
        + $I->at(1,2) * $ty
        + $I->at(2,2) * $tz;

    return pdl(double, [$i, $j, $k]);
}

# ----------------------------------------------------------------------
# Bounds and integer voxel index
# ----------------------------------------------------------------------


sub voxel_in_bounds {
    my ($img, @args) = @_;

    my ($x, $y, $z) = _coords('voxel_in_bounds', @args);

    my ($nx, $ny, $nz) = _dims3($img);

    return 0 if $x < 0 || $x >= $nx;
    return 0 if $y < 0 || $y >= $ny;
    return 0 if $z < 0 || $z >= $nz;

    return 1;
}


sub voxel_index {
    my ($img, @args) = @_;

    my ($x, $y, $z) = _coords('voxel_index', @args);

    my ($nx, $ny, $nz) = _dims3($img);

    # Round to nearest integer.
    # Half values are rounded away from zero:
    #
    #   20.7  -> 21
    #   20.5  -> 21
    #   -0.5  -> -1
    #   -1.5  -> -2
    #
    my $i = $x >= 0 ? int($x + 0.5) : int($x - 0.5);
    my $j = $y >= 0 ? int($y + 0.5) : int($y - 0.5);
    my $k = $z >= 0 ? int($z + 0.5) : int($z - 0.5);

    return pdl(long, [$i, $j, $k]);
}


# ----------------------------------------------------------------------
# Voxel values
# ----------------------------------------------------------------------

sub voxel_value {
    my ($img, @args) = @_;

    my ($x, $y, $z) = _coords('voxel_value', @args);

    die "voxel_value(): indices must be integers\n"
        unless _is_integer($x)
            && _is_integer($y)
            && _is_integer($z);

    my ($nx, $ny, $nz) = _dims3($img);

    die "voxel_value(): index out of bounds\n"
        if $x < 0 || $x >= $nx
        || $y < 0 || $y >= $ny
        || $z < 0 || $z >= $nz;

    return $img->at($x, $y, $z);
}

sub voxel_value_at {
    my ($img, @args) = @_;

    my ($x, $y, $z, $t);

    if (@args == 1 && ref($args[0]) eq 'ARRAY') {
        my @c = @{ $args[0] };

        die "voxel_value_at(): coordinate must have 3 or 4 elements\n"
            unless @c == 3 || @c == 4;

        ($x,$y,$z,$t) = @c;
    }
    elsif (@args == 3 || @args == 4) {
        ($x,$y,$z,$t) = @args;
    }
    else {
        die "voxel_value_at(): expected x,y,z[,t] or array reference\n";
    }

    die "voxel_value_at(): indices must be integers\n"
        unless _is_integer($x)
            && _is_integer($y)
            && _is_integer($z)
            && (!defined($t) || _is_integer($t));

    my @dims = $img->dims;

    die "voxel_value_at(): image has fewer than 3 dimensions\n"
        unless @dims >= 3;

    die "voxel_value_at(): index out of bounds\n"
        if $x < 0 || $x >= $dims[0]
        || $y < 0 || $y >= $dims[1]
        || $z < 0 || $z >= $dims[2];

    if (@dims >= 4) {
        die "voxel_value_at(): time index is required for a 4D image\n"
            unless defined $t;

        die "voxel_value_at(): time index out of bounds\n"
            if $t < 0 || $t >= $dims[3];

        return $img->at($x, $y, $z, $t);
    }

    die "voxel_value_at(): time index supplied for a 3D image\n"
        if defined $t;

    return $img->at($x, $y, $z);
}

# ----------------------------------------------------------------------
# World-coordinate sampling
# ----------------------------------------------------------------------

sub value_at_world {
    my ($img, @args) = @_;

    my ($x, $y, $z) = _coords('value_at_world', @args);

    my $v = world_to_voxel($img, $x, $y, $z);

    # The nearest voxel. int() would take the voxel before it when rounding
    # errors give 1.9999999999999998 for 2.
    return voxel_value_at($img, voxel_index($img, $v->list)->list);
}

# ----------------------------------------------------------------------
# Trilinear interpolation
# ----------------------------------------------------------------------

sub value_at_world_linear {
    my ($img, @args) = @_;

    my ($x, $y, $z) = _coords('value_at_world_linear', @args);

    my $v = world_to_voxel($img, $x, $y, $z);

    my $fx = $v->at(0);
    my $fy = $v->at(1);
    my $fz = $v->at(2);

    my ($nx, $ny, $nz) = _dims3($img);

    # Rounding errors must not put the centre of an outermost voxel outside:
    # up to 1e-4 of a voxel is moved back to the edge.
    for ([\$fx, $nx - 1], [\$fy, $ny - 1], [\$fz, $nz - 1]) {
        my ($f, $last) = @$_;
        $$f = 0     if $$f < 0     && $$f > -1e-4;
        $$f = $last if $$f > $last && $$f < $last + 1e-4;
    }

    die "value_at_world_linear(): world coordinate is outside image\n"
        if $fx < 0 || $fy < 0 || $fz < 0
        || $fx > $nx - 1
        || $fy > $ny - 1
        || $fz > $nz - 1;

    my $x0 = int($fx);
    my $y0 = int($fy);
    my $z0 = int($fz);

    my $x1 = $x0 + 1;
    my $y1 = $y0 + 1;
    my $z1 = $z0 + 1;

    # At the upper edge there is no x+1/y+1/z+1 voxel.
    # Clamp the neighbor to the edge voxel.
    $x1 = $nx - 1 if $x1 >= $nx;
    $y1 = $ny - 1 if $y1 >= $ny;
    $z1 = $nz - 1 if $z1 >= $nz;

    my $dx = $fx - $x0;
    my $dy = $fy - $y0;
    my $dz = $fz - $z0;

    my $c000 = $img->at($x0,$y0,$z0);
    my $c100 = $img->at($x1,$y0,$z0);
    my $c010 = $img->at($x0,$y1,$z0);
    my $c110 = $img->at($x1,$y1,$z0);

    my $c001 = $img->at($x0,$y0,$z1);
    my $c101 = $img->at($x1,$y0,$z1);
    my $c011 = $img->at($x0,$y1,$z1);
    my $c111 = $img->at($x1,$y1,$z1);

    my $c00 = $c000 * (1-$dx) + $c100 * $dx;
    my $c10 = $c010 * (1-$dx) + $c110 * $dx;
    my $c01 = $c001 * (1-$dx) + $c101 * $dx;
    my $c11 = $c011 * (1-$dx) + $c111 * $dx;

    my $c0 = $c00 * (1-$dy) + $c10 * $dy;
    my $c1 = $c01 * (1-$dy) + $c11 * $dy;

    return $c0 * (1-$dz) + $c1 * $dz;
}

1;

__END__

=head1 NAME

PDL::IO::BIDS - Read BIDS NIfTI MRI data into PDL

=head1 SYNOPSIS

  use PDL;
  use PDL::IO::BIDS qw(
      read_bids
      affine
      voxel_to_world
      world_to_voxel
      voxel_in_bounds
      voxel_index
      voxel_value
      voxel_value_at
      value_at_world
      value_at_world_linear
  );

  my $mri = read_bids("sub-01_T1w.nii.gz");

  print join(" ", $mri->dims), "\n";

  my $world = voxel_to_world($mri, 10, 20, 30);

  my $voxel = world_to_voxel($mri, 10, 20, 30);

  my $value = value_at_world_linear($mri, 10, 20, 30);

=head1 DESCRIPTION

Reads NIfTI-1 single-file images used by BIDS and imports a matching
JSON sidecar into the PDL header.

The image-to-world affine follows the NIfTI qform/sform definitions.

Nothing is exported by default.

=head1 FUNCTIONS

C<$img> is an image from L</read_bids>. Voxel indices start at 0. Three coordinates are
given as C<$x, $y, $z> or as an array reference C<[$x, $y, $z]>; world coordinates are in
the units of the file, mm for BIDS.

=head2 read_bids

=for ref

Read a NIfTI-1 image (.nii, .nii.gz) and its JSON sidecar into an ndarray.

    my $img = read_bids('sub-01_T1w.nii.gz');

The dims are those of the file, C<(x, y, z)> or C<(x, y, z, t)>. The values are scaled
with C<scl_slope> and C<scl_inter>, unless C<scl_slope> is 0. Data types: uint8, int16,
int32, float32 and float64, of either byte order. C<.gz> files are read through the
C<gzip> program.

The header, C<< $img->hdr >>, holds the NIfTI fields (C<dim>, C<pixdim>, C<srow_x>, ...).
If there is a file of the same name that ends in C<.json>, its keys are added to the
header; all of them are also in C<< $img->hdr->{_bids} >>.

Dies if the file is not NIfTI-1, is truncated or has another data type.

=head2 affine

=for ref

The 4x4 matrix from voxel to world coordinates.

    my $A = affine($img);

From the sform if C<sform_code> is above 0, else from the qform if C<qform_code> is above
0, else from the voxel sizes alone. The element of row C<r> and column C<c> is
C<< $A->at(c, r) >>.

=head2 voxel_to_world

=for ref

World coordinates of a voxel position, as an ndarray (3).

    my $world = voxel_to_world($img, $i, $j, $k);

=head2 world_to_voxel

=for ref

Voxel position of world coordinates, as an ndarray (3), not rounded.

    my $voxel = world_to_voxel($img, $x, $y, $z);

=head2 voxel_in_bounds

=for ref

1 if a voxel position is in the image, else 0.

    my $ok = voxel_in_bounds($img, $i, $j, $k);

In the image means from 0 up to, but not including, the dim of each axis.

=head2 voxel_index

=for ref

A voxel position rounded to the nearest voxel, as an ndarray (3) of type long.

    my $index = voxel_index($img, $i, $j, $k);

Halves are rounded away from 0. The result can be outside the image.

=head2 voxel_value

=for ref

Value of a voxel of a 3-D image.

    my $value = voxel_value($img, $i, $j, $k);

Dies if an index is not an integer or is outside the image.

=head2 voxel_value_at

=for ref

Value of a voxel of a 3-D or 4-D image.

    my $value = voxel_value_at($img, $i, $j, $k);        # 3-D
    my $value = voxel_value_at($img, $i, $j, $k, $t);    # 4-D

Dies if an index is not an integer or is outside the image.

=head2 value_at_world

=for ref

Value of a 3-D image at world coordinates, without interpolation.

    my $value = value_at_world($img, $x, $y, $z);

The value of the nearest voxel. Dies outside the image, whose edge is half a voxel beyond the
centres of the outermost voxels.

=head2 value_at_world_linear

=for ref

Value of a 3-D image at world coordinates, by trilinear interpolation.

    my $value = value_at_world_linear($img, $x, $y, $z);

Dies outside the volume between the centres of the outermost voxels; up to 1e-4 of a voxel is
taken as a rounding error.

=head1 AUTHOR

goosh_cpan E<lt>goosh@cpan.orgE<gt>

=head1 COPYRIGHT AND LICENSE

Copyright (c) 2026 by goosh_cpan.

This is free software; you can redistribute it and/or modify it under the same terms as the
Perl 5 programming language system itself. See the file F<LICENSE>.

=cut
