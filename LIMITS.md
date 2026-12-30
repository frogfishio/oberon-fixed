# Limits

## bits
- Value: 64, 63, 2, 1
- Why: a raw number is an INTEGER of 64 bits with a sign, so 63 bits are left without one. A number needs one bit, and a sign one more.
  No more bits stand behind the point than there are: so `Make(8, 16, f)`, the two sizes swapped, is an error. Without this, numbers whose
  first bits behind the point are always zero would be possible.
- At the limit: `Make` and `MakeWith` return `BadFormat`, and the Format is unchanged.

## fixed-by-the-standard
- Value: 0.5, 3, 20, 64, 65, 67, 201, 4294967296.0, 4611686018427387904.0
- Why: IEEE 754 gives a REAL 53 bits, and an INTEGER has 64. `FromReal` takes a REAL from 2^62 on, the last value, apart in pieces of 64 and 32
  bits, the one before it. A size of 64 bits has at most 20 digits. A number with 64 bits behind the point has at most 64 digits there, so
  its text has at most 67 bytes with a minus, a 0 and the point. The middle between two steps, 0.5 of a step, has at most 65 digits. So of a
  text that is read 65 digits behind the point are kept, and whether anything but zeros follows. `Fixed.Strings` shortens longer
  runs of digits in the same way; 3 runs with 3 other characters between them are 201 bytes, and a number has only 2 others, the minus and the
  point. With other numbers results would be wrong.
- At the limit: nothing is lost. Every finite REAL, and a text of any length, is rounded once and then checked against the Format.
