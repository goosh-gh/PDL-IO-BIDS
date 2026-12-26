use strict;
use warnings;

use Test::More;

use PDL;
use PDL::IO::BIDS qw(
    voxel_to_world
    voxel_value
    value_at_world
    value_at_world_linear
);

# With voxels of 0.7 mm, the way to world coordinates and back gives positions such as
# 1.9999999999999998. The voxel found must not depend on that.

my @n   = (10, 9, 8);
my $img = sequence(double, @n);
$img->sethdr({
    sform_code => 1,
    srow_x     => [0.7, 0,   0,   -9.1],
    srow_y     => [0,   0.7, 0,   -12.6],
    srow_z     => [0,   0,   0.7, -7.2],
});

my (@nearest, @linear);
for my $k (0 .. $n[2] - 1) {
    for my $j (0 .. $n[1] - 1) {
        for my $i (0 .. $n[0] - 1) {
            my @w    = voxel_to_world($img, $i, $j, $k)->list;
            my $want = voxel_value($img, $i, $j, $k);
            my $near = eval { value_at_world($img, @w) };
            my $lin  = eval { value_at_world_linear($img, @w) };
            push @nearest, "$i,$j,$k" if !defined $near || $near != $want;
            push @linear,  "$i,$j,$k" if !defined $lin || abs($lin - $want) > 1e-6;
        }
    }
}
is scalar(@nearest), 0, 'value_at_world at the centre of every voxel';
is scalar(@linear),  0, 'value_at_world_linear at the centre of every voxel';

# value_at_world takes the nearest voxel, up to the outer faces of the image
my $at = sub { my $f = shift; $f->($img, voxel_to_world($img, @_)->list) };
is $at->(\&value_at_world, 1.7, 2.4, 3.6), voxel_value($img, 2, 2, 4), 'rounded, not truncated';
is $at->(\&value_at_world, -0.4, 0, 0), voxel_value($img, 0, 0, 0), 'in the outer half of the first voxel';
is $at->(\&value_at_world, 9.4, 8, 7), voxel_value($img, 9, 8, 7), 'in the outer half of the last voxel';
for my $p ([-0.6, 0, 0], [9.6, 0, 0], [0, 0, 7.6]) {
    ok !defined eval { $at->(\&value_at_world, @$p); }, "value_at_world dies at voxel position @$p";
    like $@, qr/out of bounds/, '... with a message';
}

# value_at_world_linear: only rounding errors are let through
for my $p ([-0.01, 0, 0], [9.01, 0, 0], [0, 8.01, 0]) {
    ok !defined eval { $at->(\&value_at_world_linear, @$p); }, "value_at_world_linear dies at voxel position @$p";
    like $@, qr/outside image/, '... with a message';
}

done_testing;
