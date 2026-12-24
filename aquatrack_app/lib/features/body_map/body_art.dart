import 'dart:ui';

/// Original Wafubi artwork, drawn on a 400 x 600 canvas.
///
/// Paths use absolute M, C, L and Z commands separated by spaces.
const Size bodyArtSize = Size(400, 600);

/// Top of the head and bottom of the figure: the range the water covers.
const double bodyArtTop = 20;

class OrganArt {
  /// Closed shapes.
  final List<String> fills;

  /// Fine details on top of the shapes.
  final List<String> lines;

  /// Vessels and airways: a path and its thickness.
  final List<(String, double)> tubes;

  const OrganArt({
    this.fills = const [],
    this.lines = const [],
    this.tubes = const [],
  });
}

const String bodyOutline =
    'M 200 20 C 234 20 255 48 254 84 C 260 82 262 92 258 104 C 256 112 '
    '252 114 250 112 C 247 130 243 143 234 152 C 229 158 228 171 230 '
    '185 C 236 203 266 210 296 221 C 326 232 343 254 347 292 C 351 336 '
    '357 372 364 420 C 372 474 380 530 388 650 C 376 650 360 650 348 '
    '650 C 340 560 326 480 314 424 C 309 398 305 374 302 350 C 300 392 '
    '288 424 286 462 C 285 510 302 560 308 650 C 270 650 230 650 200 '
    '650 C 170 650 130 650 92 650 C 98 560 115 510 114 462 C 112 424 '
    '100 392 98 350 C 95 374 91 398 86 424 C 74 480 60 560 52 650 C 40 '
    '650 24 650 12 650 C 20 530 28 474 36 420 C 43 372 49 336 53 292 C '
    '57 254 74 232 104 221 C 134 210 164 203 170 185 C 172 171 171 158 '
    '166 152 C 157 143 153 130 150 112 C 148 114 144 112 142 104 C 138 '
    '92 140 82 146 84 C 145 48 166 20 200 20 Z';

/// In painting order: the heart sits in front of the lungs.
const Map<String, OrganArt> organArt = {
  'muscles': OrganArt(
    fills: [
      'M 80 248 C 84 246 88 250 87 256 C 96 276 99 310 93 344 C 89 366 80 '
          '382 75 396 C 74 404 72 412 68 412 C 64 412 63 404 64 396 C 56 372 '
          '53 336 56 306 C 58 282 66 268 74 258 C 75 253 77 249 80 248 Z',
    ],
    lines: [
      'M 80 270 C 86 304 83 350 73 384',
      'M 71 282 C 71 314 70 350 69 376',
      'M 63 304 C 61 326 62 346 65 362',
    ],
  ),
  'bones': OrganArt(
    fills: [
      'M 318 250 C 326 242 338 248 337 259 C 336 268 332 272 333 284 C '
          '335 322 341 356 346 384 C 348 392 356 396 355 404 C 354 412 345 '
          '412 342 408 C 337 413 328 410 329 402 C 330 394 334 390 332 382 C '
          '327 352 323 320 321 288 C 320 274 310 260 318 250 Z',
    ],
  ),
  'kidneys': OrganArt(
    tubes: [
      ('M 236 441 C 224 446 217 476 211 526', 4.0),
      ('M 164 441 C 176 446 183 476 189 526', 4.0),
    ],
    fills: [
      'M 240 410 C 258 406 267 426 263 446 C 259 466 242 473 234 463 C '
          '228 455 237 449 236 440 C 235 432 226 430 228 420 C 229 413 234 '
          '411 240 410 Z',
      'M 160 410 C 142 406 133 426 137 446 C 141 466 158 473 166 463 C '
          '172 455 163 449 164 440 C 165 432 174 430 172 420 C 171 413 166 '
          '411 160 410 Z',
      'M 200 516 C 218 514 231 524 228 540 C 225 554 212 562 200 562 C '
          '188 562 175 554 172 540 C 169 524 182 514 200 516 Z',
    ],
  ),
  'lungs': OrganArt(
    tubes: [
      ('M 200 192 L 200 240', 9.0),
      ('M 200 238 C 202 250 214 254 226 262', 6.0),
      ('M 200 238 C 198 250 186 254 174 262', 6.0),
    ],
    fills: [
      'M 187 238 C 179 222 162 222 150 238 C 129 264 116 306 116 347 C '
          '116 364 125 370 138 363 C 152 355 166 353 177 358 C 186 361 189 '
          '353 188 341 C 186 310 190 270 187 238 Z',
      'M 213 238 C 221 222 238 222 250 238 C 271 264 284 306 284 347 C '
          '284 364 275 370 262 363 C 248 355 236 353 226 357 C 216 360 213 '
          '352 214 341 C 216 320 209 300 210 280 C 211 264 210 248 213 238 Z',
    ],
    lines: [
      'M 174 262 C 160 272 150 292 146 318',
      'M 174 262 C 168 284 166 306 164 332',
      'M 158 280 C 146 286 138 298 134 312',
      'M 226 262 C 240 272 252 292 256 318',
      'M 242 280 C 254 288 262 300 266 314',
      'M 250 300 C 252 320 252 332 250 342',
    ],
  ),
  'heart': OrganArt(
    tubes: [
      ('M 203 298 C 199 278 207 268 217 270 C 227 272 230 280 229 291', 8.0),
    ],
    fills: [
      'M 207 298 C 214 286 239 287 244 306 C 249 327 234 349 215 361 C '
          '199 351 181 334 181 314 C 181 297 198 289 207 298 Z',
    ],
    lines: [
      'M 212 302 C 214 318 222 332 230 340',
      'M 190 312 C 191 324 197 334 204 341',
    ],
  ),
  'brain': OrganArt(
    fills: [
      'M 203 50 C 214 43 229 49 233 60 C 243 66 245 82 238 91 C 236 103 '
          '222 110 212 105 C 208 107 203 105 203 100 Z',
      'M 197 50 C 186 43 171 49 167 60 C 157 66 155 82 162 91 C 164 103 '
          '178 110 188 105 C 192 107 197 105 197 100 Z',
    ],
    lines: [
      'M 212 59 C 221 58 224 67 217 72',
      'M 231 66 C 222 70 222 79 232 82',
      'M 211 82 C 220 79 225 88 217 95',
      'M 228 92 C 224 96 223 99 224 102',
      'M 203 72 C 207 72 209 74 210 77',
      'M 188 59 C 179 58 176 67 183 72',
      'M 169 66 C 178 70 178 79 168 82',
      'M 189 82 C 180 79 175 88 183 95',
      'M 172 92 C 176 96 177 99 176 102',
      'M 197 72 C 193 72 191 74 190 77',
    ],
  ),
};

Path parseArtPath(String data) {
  final path = Path();
  final tokens = data.split(' ');
  var i = 0;
  double next() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    switch (tokens[i++]) {
      case 'M':
        path.moveTo(next(), next());
      case 'L':
        path.lineTo(next(), next());
      case 'C':
        // One command may carry several curves.
        do {
          path.cubicTo(next(), next(), next(), next(), next(), next());
        } while (i < tokens.length && double.tryParse(tokens[i]) != null);
      case 'Z':
        path.close();
      case final other:
        throw FormatException('Unsupported path command', other);
    }
  }
  return path;
}
