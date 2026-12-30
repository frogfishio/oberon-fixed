# Fixed for Oberon

Fixed-point numbers of 2 to 64 bits: read, calculate and write the numbers of controllers, sensors and signal processors, and get the same
bits as they do.

```oberon
MODULE Main;
IMPORT Fixed, Fixed.Strings, Text, Con := IO.Console;

(* A controller sends a temperature as 16 bits, 8 of them behind the point: 5952 means 23.25. *)
PROCEDURE main(): INTEGER;
VAR f: Fixed.Format; gain, warm, hot, at, status: INTEGER; text: STRING;
BEGIN
  ASSERT(Fixed.Make(16, 8, f) = Fixed.Ok);
  ASSERT(Strings.Parse(f, "1.5", gain, at) = Fixed.Ok);
  ASSERT(Fixed.Multiply(f, 5952, gain, warm) = Fixed.Ok);
  ASSERT(Strings.Format(f, warm, text) = Fixed.Ok);
  status := Con.PrintLine("raw " + Text.FromInt(warm) + " is " + text);
  status := Fixed.Multiply(f, warm, 4 * 256, hot);        (* 4 * 256 is 4.0 in this format *)
  IF status # Fixed.Ok THEN status := Con.PrintLine("four times as much: " + Strings.Describe(status)) END;
  RETURN 0
END main;
END Main.
```

It prints:

```text
raw 8928 is 34.875
four times as much: the result does not fit in the format
```

## This or @oberon/decimal?

Both hold a whole number and the place of a point. The difference is what the point counts:

- Here it counts **bits**. 23.25 is 5952 / 256, as a device sends it. 0.1 does not exist: with 8 bits behind the point the nearest number is
  0.1015625. A result has to fit in the 16 or 32 bits of the device, and is rounded, stopped or wrapped as the device does it.
- In @oberon/decimal it counts **decimal digits**. 0.1 is exactly 0.1, and 0.1 + 0.2 is 0.3.

So take this library when the bits come from a machine or go to one: Q15 samples, registers of a sensor, a filter that has to give what the
controller gives. Take @oberon/decimal for money, and for everything that people count in decimals.

## Install

The commands below use a Unix shell. Gritpack shows you the [Oberon](https://oberonlang.org) compiler licence and asks you to accept it.

```sh
curl -fsSL https://get.gritpack.org/install/gritpack | sh
export PATH="$HOME/.frogfish/gritpack/bin:$PATH"
gritpack install oberon
oberon new demo
cd demo
gritpack add @oberon/fixed 1.0.0
gritpack add @oberon/stdlib 1.0.0
```

Then put the program above in `src/main.ob` and run it with `oberon run`.

## The same result as your controller

Much code for controllers rounds by adding a half and shifting, and stops at the largest number. Look at yours. The defaults here do neither: they round
from the middle to the even number, which adds no drift over many steps, and refuse what does not fit. If you copy a controller, set both
options:

```oberon
MODULE Main;
IMPORT Fixed, Text, Con := IO.Console;

(* The same as this line of C on the controller, for numbers with 15 of 16 bits behind the point:
   r = (a * b + 0x4000) >> 15;  and then  r = r > 32767 ? 32767 : r;  *)
PROCEDURE main(): INTEGER;
VAR q15: Fixed.Format; o: Fixed.Options; r, status: INTEGER;
BEGIN
  Fixed.Defaults(o);
  o.rounding := Fixed.HalfCeiling;   (* add a half, then shift *)
  o.overflow := Fixed.Saturate;      (* stop at the largest number *)
  ASSERT(Fixed.MakeWith(16, 15, o, q15) = Fixed.Ok);
  ASSERT(Fixed.Multiply(q15, -3, 16384, r) = Fixed.Ok);
  status := Con.PrintLine("-3 * 0.5 gives " + Text.FromInt(r));
  ASSERT(Fixed.Multiply(q15, -32768, -32768, r) = Fixed.Ok);
  status := Con.PrintLine("-1 * -1 gives " + Text.FromInt(r));
  RETURN 0
END main;
END Main.
```

It prints:

```text
-3 * 0.5 gives -1
-1 * -1 gives 32767
```

With the defaults the first would be -2, and the second `TooLarge`.

| Your code in C | `rounding` |
| --- | --- |
| `(a * b + 0x4000) >> 15` | `HalfCeiling` |
| `(a * b) >> 15` | `Floor` |
| `(a * b) / 32768` | `TowardZero` |

| Your code in C | `overflow` |
| --- | --- |
| cuts at 32767 and -32768, or uses an instruction that saturates | `Saturate` |
| stores the result in an `int16_t` without a check | `Wrap` |

The names are for C compilers that shift a negative number with its sign, as all common ones do.


### A sum of products

A filter adds many products. Some controllers keep the products whole, in a wide register, and round only the sum. `Multiply` rounds each
product, so adding its results can give other bits. To round once, add plain INTEGER products, and let `Convert` round the sum:

```oberon
MODULE Main;
IMPORT Fixed, Text, Con := IO.Console;

(* A filter with three taps. Samples and gains have 15 of 16 bits behind the point, so a whole product has 30. *)
PROCEDURE main(): INTEGER;
VAR q15, whole: Fixed.Format; o: Fixed.Options; i, sum, one, each, once, status: INTEGER; sample, gain: ARRAY 3 OF INTEGER;
BEGIN
  Fixed.Defaults(o); o.rounding := Fixed.HalfCeiling; o.overflow := Fixed.Saturate;
  ASSERT((Fixed.MakeWith(16, 15, o, q15) = Fixed.Ok) & (Fixed.Make(64, 30, whole) = Fixed.Ok));
  FOR i := 0 TO 2 DO sample[i] := 3; gain[i] := 5461 END;
  sum := 0; each := 0;
  FOR i := 0 TO 2 DO
    sum := sum + sample[i] * gain[i];                                   (* a plain product, nothing is rounded *)
    ASSERT(Fixed.Multiply(q15, sample[i], gain[i], one) = Fixed.Ok);    (* rounded, each time *)
    ASSERT(Fixed.Add(q15, each, one, each) = Fixed.Ok)
  END;
  ASSERT(Fixed.Convert(whole, sum, q15, once) = Fixed.Ok);              (* rounded here, once *)
  status := Con.PrintLine("rounded once: " + Text.FromInt(once) + ", each product rounded: " + Text.FromInt(each));
  RETURN 0
END main;
END Main.
```

```text
rounded once: 1, each product rounded: 0
```

The exact sum is 1.4999 steps, and each product is a little less than half a step. Two numbers with 15 bits behind the point give a product
with 30, which is why the Format of the sum is `Make(64, 30, whole)`.

**The plain sum has to fit in an INTEGER of 64 bits**, and there is no status for it: if it does not fit, `+` stops the program. Products of two numbers of 16 bits
with a sign are at most 2^30, so there is room for billions of them. Products of two numbers of 32 bits with a sign go up to 2^62, and two
of those can already be too much.

## Formats

```oberon
PROCEDURE Make*(bits, fraction: INTEGER; VAR f: Format): INTEGER;
PROCEDURE Defaults*(VAR o: Options);
PROCEDURE MakeWith*(bits, fraction: INTEGER; o: Options; VAR f: Format): INTEGER;
PROCEDURE Range*(f: Format; VAR least, greatest: INTEGER): INTEGER;
```

**`Make`** says how many bits a number has in all, with its sign, and how many of them stand behind the point. A raw number `r` means
r / 2^fraction. **`MakeWith`** takes [options](#options) too. **`Range`** gives the smallest and the largest raw number.

| Written as | Call | From | To |
| --- | --- | --- | --- |
| Q15, 16 bits | `Make(16, 15, f)` | -1 | 0.999969482421875 |
| Q31, 32 bits | `Make(32, 31, f)` | -1 | a little less than 1 |
| 16 bits, 8 behind the point | `Make(16, 8, f)` | -128 | 127.99609375 |
| 12 bits without a sign, none behind the point | `MakeWith(12, 0, o, f)` with `o.unsigned := TRUE` | 0 | 4095 |

Names such as Q8.8 are not used the same way everywhere: some count the sign as one of the bits in front, others do not. So count
the bits.

The raw numbers are plain INTEGERs. Read them from the device as you read other numbers, for example with `Binary` from the standard
library. Numbers of the same Format can be compared as they are.

## Calculating

```oberon
PROCEDURE Add*(f: Format; a, b: INTEGER; VAR raw: INTEGER): INTEGER;
PROCEDURE Subtract*(f: Format; a, b: INTEGER; VAR raw: INTEGER): INTEGER;
PROCEDURE Multiply*(f: Format; a, b: INTEGER; VAR raw: INTEGER): INTEGER;
PROCEDURE Divide*(f: Format; a, b: INTEGER; VAR raw: INTEGER): INTEGER;
PROCEDURE Convert*(from: Format; a: INTEGER; to: Format; VAR raw: INTEGER): INTEGER;
```

Every result is calculated as if with all digits, then rounded once and checked against the Format. `raw` may be the same variable as an
operand.

Both operands have the point of the Format, so with 8 bits behind the point the number 2 is written 512, and 2 means 2 / 256.
For the negative of a number, use `Subtract(f, 0, a, raw)`: the least number has none, and `Subtract` says so.

**`Convert`** makes a number of one Format one of another. To calculate with numbers of two Formats, convert one first.

A division by zero is always `DivideByZero`, also with `Saturate` and `Wrap`.

## Texts and REALs

```oberon
PROCEDURE FromReal*(f: Format; x: REAL; VAR raw: INTEGER): INTEGER;
PROCEDURE ToReal*(f: Format; raw: INTEGER; VAR x: REAL): INTEGER;
```

In `Fixed.Strings`, for values of type STRING:

```oberon
PROCEDURE Parse*(f: Fixed.Format; text: STRING; VAR raw, errorAt: INTEGER): INTEGER;
PROCEDURE Format*(f: Fixed.Format; raw: INTEGER; VAR text: STRING): INTEGER;
PROCEDURE Describe*(status: INTEGER): STRING;
```

In `Fixed`, for arrays of bytes and without a heap:

```oberon
PROCEDURE FromText*(f: Format; src: ARRAY OF BYTE; part: Bytes.Range; VAR raw, errorAt: INTEGER): INTEGER;
PROCEDURE ToText*(f: Format; raw: INTEGER; VAR dst: ARRAY OF BYTE; VAR written: INTEGER): INTEGER;
```

**A text** is an optional minus, at least one digit, and if there is a point, at least one digit behind it: `7`, `-0.50`, `007`. No plus, no
blanks, no exponent, no commas. It may have any number of digits, and all of them count: the exact number is rounded once. `errorAt` is the
place of the first thing that is wrong, counted from 0, or -1.

The names differ from `Parse` and `Format` of @oberon/decimal only in the module `Fixed` itself, because `Format` is a type there; `Fixed.Strings`
has the same names as `Decimal.Strings`.

`Format` and `ToText` write a number with all its digits, so nothing is lost, and reading the text gives the same raw number again. That can be
long: the smallest step of Q15 is 0.000030517578125. For fewer digits take `ToReal` and format that. An array of `Fixed.MaxText` bytes, 67, is
enough for every number.

`ToReal` is exact for numbers of up to 53 bits. Beyond that you get the nearest REAL.

## Options

Call `Defaults(o)`, then change what you need.

| `rounding` | 1.5 steps | 2.5 steps | -1.5 steps | -1.2 steps | What it does |
| --- | --- | --- | --- | --- | --- |
| `HalfEven`, the default | 2 | 2 | -2 | -1 | to the nearest, from the middle to the even number |
| `HalfUp` | 2 | 3 | -2 | -1 | to the nearest, from the middle away from zero |
| `HalfCeiling` | 2 | 3 | -1 | -1 | to the nearest, from the middle up |
| `TowardZero` | 1 | 2 | -1 | -1 | cuts off |
| `Floor` | 1 | 2 | -2 | -2 | down |

| `overflow` | 40000 as 16 bits with a sign | -40000 |
| --- | --- | --- |
| `Refuse`, the default | `TooLarge`, nothing changes | `TooLarge` |
| `Saturate` | 32767 | -32768 |
| `Wrap` | -25536 | 25536 |

`unsigned := TRUE` makes a Format without negative numbers.

## What can go wrong

Every call that can fail returns a status, and unless it is `Ok`, the result is what it was before.

| Status | Meaning |
| --- | --- |
| `Ok` | done |
| `BadFormat` | `Make`: there are no such sizes. Other calls: no `Make` succeeded for this Format |
| `TooLarge` | the result does not fit, and `overflow` is `Refuse` |
| `DivideByZero` | what it says |
| `BadNumber` | an operand is not a number of its Format, or a REAL is infinite or not a number |
| `InvalidOption` | `rounding` or `overflow` is not one of the values above. Did you call `Defaults`? |
| `Syntax` | the text has another form |
| `InvalidRange` | `FromText`: the part is not inside the array |
| `NoSpace` | `ToText`: the array is too short |

## Limits

- 2 to 64 bits with a sign, 1 to 63 without, because a raw number is an INTEGER.
- As many bits behind the point as there are bits, not more.
- Only the result has to fit. Products of 128 bits on the way are exact.
- [LIMITS.md](LIMITS.md) names every number in the code that could be a limit, and why it has its value.

The library has no numbers of 64 bits without a sign, no roots, logarithms or sines, and no calls for whole arrays.

`Fixed` works with `--heap none`; `Fixed.Strings` needs a heap.

## Running the tests

```sh
git clone https://github.com/frogfishio/oberon-fixed.git
cd oberon-fixed
gritpack sync
oberon run --member tests
oberon run --member tests/small
oberon run --member tests/strings
oberon run --member tests/wide
oberon run --member tests/filter
```

Exit status 0 means that every test passed. A failure names the line that failed.

- `tests` holds results worked out by hand, and everything that is refused.
- `tests/small` tries every format of up to 8 bits, with all roundings and all three ways of overflow, for every pair of numbers. The other
  side uses fractions of whole numbers and the definition of each rounding.
- `tests/wide` compares formats of 2 to 64 bits with `@oberon/bignum`: numbers at the edges, random ones, exact middles, REALs, and texts of
  up to 400 digits.
- `tests/strings` compares the calls for STRING with those for arrays.
- `tests/filter` is the sum of products shown above, as a program that prints it; `tests` checks the same sum.

## Learn more

- [oberonlang.org](https://oberonlang.org) teaches the language and has its reference.
- [gritpack.org](https://gritpack.org/install/) explains the package manager.

## Licence

[MIT](LICENSE). Copyright (c) 2026 Alexander R. Croft. Published by Frogfish LLC.
