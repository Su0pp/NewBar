pragma Singleton
import QtQuick
import Quickshell

// The launcher's calculator. evaluate("2*(3+4)") gives { expr, value, text } or
// null when the text is neither arithmetic nor a unit conversion ("5 km in mi").
// It is a small parser of its own (numbers, + - * / % ^, brackets, a few
// functions and constants) and never runs the text as code. Angles are in radians.
Singleton {
    id: root

    readonly property var constants: ({
            pi: Math.PI,
            e: Math.E,
            tau: Math.PI * 2
        })

    readonly property var functions: ({
            sqrt: Math.sqrt,
            cbrt: Math.cbrt,
            abs: Math.abs,
            sin: Math.sin,
            cos: Math.cos,
            tan: Math.tan,
            asin: Math.asin,
            acos: Math.acos,
            atan: Math.atan,
            ln: Math.log,
            log: Math.log10,
            log2: Math.log2,
            exp: Math.exp,
            floor: Math.floor,
            ceil: Math.ceil,
            round: Math.round,
            pow: Math.pow,
            min: Math.min,
            max: Math.max
        })

    // text -> list of tokens { t: "num"|"op"|"id", v }, or null for anything else
    function tokenize(src) {
        const out = [];
        let i = 0;
        while (i < src.length) {
            const c = src[i];
            if (/\s/.test(c)) {
                i++;
            } else if (/[0-9.]/.test(c)) {
                const m = /^(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?/.exec(src.slice(i));
                if (!m)
                    return null;
                out.push({
                    t: "num",
                    v: parseFloat(m[0])
                });
                i += m[0].length;
            } else if (c === "*" && src[i + 1] === "*") {
                out.push({
                    t: "op",
                    v: "^"
                });
                i += 2;
            } else if ("+-*/%^(),".indexOf(c) !== -1) {
                out.push({
                    t: "op",
                    v: c
                });
                i++;
            } else if (c === "×" || c === "·" || c === "x" || c === "X") {
                out.push({
                    t: "op",
                    v: "*"
                });
                i++;
            } else if (c === "÷") {
                out.push({
                    t: "op",
                    v: "/"
                });
                i++;
            } else if (/[a-zA-Z]/.test(c)) {
                const m = /^[a-zA-Z][a-zA-Z0-9]*/.exec(src.slice(i));
                out.push({
                    t: "id",
                    v: m[0].toLowerCase()
                });
                i += m[0].length;
            } else {
                return null;
            }
        }
        return out;
    }

    // a number as the user should read it
    function format(v, digits) {
        if (v === 0)
            return "0";
        const a = Math.abs(v);
        if (a >= 1e15 || a < 1e-6)
            return v.toExponential(6).replace(/\.?0+e/, "e");
        return String(Number(v.toPrecision(digits || 12)));
    }

    // ---- unit conversion ------------------------------------------------------
    // name -> [category, size in the category's base unit, symbol shown]. Names are
    // lower case with spaces dropped; a plural "s" is optional (see findUnit).
    readonly property var units: {
        const u = {};
        function add(cat, factor, sym, names) {
            for (const n of names)
                u[n] = [cat, factor, sym];
        }
        // length, base metre
        add("length", 1, "m", ["m", "meter", "metre"]);
        add("length", 1000, "km", ["km", "kilometer", "kilometre"]);
        add("length", 0.01, "cm", ["cm", "centimeter", "centimetre"]);
        add("length", 0.001, "mm", ["mm", "millimeter", "millimetre"]);
        add("length", 1609.344, "mi", ["mi", "mile"]);
        add("length", 0.3048, "ft", ["ft", "foot", "feet"]);
        add("length", 0.0254, "in", ["in", "inch", "inches"]);
        add("length", 0.9144, "yd", ["yd", "yard"]);
        add("length", 1852, "nmi", ["nmi", "nauticalmile"]);
        // mass, base kilogram
        add("mass", 1, "kg", ["kg", "kilogram", "kilo"]);
        add("mass", 0.001, "g", ["g", "gram"]);
        add("mass", 0.000001, "mg", ["mg", "milligram"]);
        add("mass", 1000, "t", ["t", "tonne"]);
        add("mass", 0.45359237, "lb", ["lb", "lbs", "pound"]);
        add("mass", 0.028349523125, "oz", ["oz", "ounce"]);
        add("mass", 6.35029318, "st", ["st", "stone"]);
        // volume, base litre (US measures)
        add("volume", 1, "L", ["l", "liter", "litre"]);
        add("volume", 0.001, "ml", ["ml", "milliliter", "millilitre"]);
        add("volume", 0.01, "cl", ["cl", "centiliter"]);
        add("volume", 0.1, "dl", ["dl", "deciliter"]);
        add("volume", 3.785411784, "gal", ["gal", "gallon"]);
        add("volume", 0.946352946, "qt", ["qt", "quart"]);
        add("volume", 0.473176473, "pt", ["pt", "pint"]);
        add("volume", 0.2365882365, "cup", ["cup"]);
        add("volume", 0.0295735295625, "fl oz", ["floz", "fluidounce"]);
        add("volume", 0.01478676478125, "tbsp", ["tbsp", "tablespoon"]);
        add("volume", 0.00492892159375, "tsp", ["tsp", "teaspoon"]);
        // speed, base m/s
        add("speed", 1, "m/s", ["m/s", "mps"]);
        add("speed", 1 / 3.6, "km/h", ["km/h", "kmh", "kph"]);
        add("speed", 0.44704, "mph", ["mph"]);
        add("speed", 0.514444444, "kn", ["kn", "knot", "kt"]);
        add("speed", 0.3048, "ft/s", ["ft/s", "fps"]);
        // area, base square metre
        add("area", 1, "m²", ["m2", "sqm"]);
        add("area", 1000000, "km²", ["km2", "sqkm"]);
        add("area", 10000, "ha", ["ha", "hectare"]);
        add("area", 4046.8564224, "acre", ["acre"]);
        add("area", 0.09290304, "ft²", ["ft2", "sqft"]);
        add("area", 0.00064516, "in²", ["in2", "sqin"]);
        add("area", 2589988.110336, "mi²", ["mi2", "sqmi"]);
        // data, base byte (kB = 1000 B, KiB = 1024 B)
        add("data", 1, "B", ["b", "byte"]);
        add("data", 1000, "kB", ["kb", "kilobyte"]);
        add("data", 1e6, "MB", ["mb", "megabyte"]);
        add("data", 1e9, "GB", ["gb", "gigabyte"]);
        add("data", 1e12, "TB", ["tb", "terabyte"]);
        add("data", 1024, "KiB", ["kib", "kibibyte"]);
        add("data", 1048576, "MiB", ["mib", "mebibyte"]);
        add("data", 1073741824, "GiB", ["gib", "gibibyte"]);
        add("data", 1099511627776, "TiB", ["tib", "tebibyte"]);
        add("data", 0.125, "bit", ["bit"]);
        add("data", 125, "kbit", ["kbit", "kilobit"]);
        add("data", 125000, "Mbit", ["mbit", "megabit"]);
        add("data", 125000000, "Gbit", ["gbit", "gigabit"]);
        // time, base second
        add("time", 1, "s", ["s", "sec", "second"]);
        add("time", 0.001, "ms", ["ms", "millisecond"]);
        add("time", 60, "min", ["min", "minute"]);
        add("time", 3600, "h", ["h", "hr", "hour"]);
        add("time", 86400, "d", ["d", "day"]);
        add("time", 604800, "wk", ["wk", "week"]);
        add("time", 31557600, "yr", ["y", "yr", "year"]);
        // temperature: not a plain factor, handled in convertTemp
        add("temp", 0, "°C", ["c", "celsius", "centigrade"]);
        add("temp", 1, "°F", ["f", "fahrenheit"]);
        add("temp", 2, "K", ["k", "kelvin"]);
        return u;
    }

    function findUnit(raw) {
        let n = String(raw).toLowerCase().replace(/\s+/g, "").replace(/²/g, "2").replace(/³/g, "3").replace(/[°º]/g, "");
        if (n === "")
            return null;
        if (root.units[n])
            return root.units[n];
        // a plural: miles, kilometers, inches...
        if (n.endsWith("es") && root.units[n.slice(0, -2)])
            return root.units[n.slice(0, -2)];
        if (n.endsWith("s") && root.units[n.slice(0, -1)])
            return root.units[n.slice(0, -1)];
        return null;
    }

    // temperatures go through Celsius; kind 0 = C, 1 = F, 2 = K
    function toCelsius(v, kind) {
        return kind === 0 ? v : kind === 1 ? (v - 32) * 5 / 9 : v - 273.15;
    }

    function fromCelsius(c, kind) {
        return kind === 0 ? c : kind === 1 ? c * 9 / 5 + 32 : c + 273.15;
    }

    // "5 km in mi", "100 f to c", "2*3 kg to lb": gives { expr, value, text } or null
    function convert(src) {
        const text = String(src).trim();
        const m = /^(.+)\s+(?:in|to|into|as|->)\s+(\S+(?:\s+\S+)?)$/i.exec(text);
        if (!m)
            return null;
        // the left side: an amount (maybe a sum like 2*3) followed by the unit's name
        const left = /^(.*?[\d.)])\s*([a-zA-Z°º][a-zA-Z°º\/²³0-9 ]*)$/.exec(m[1].trim());
        if (!left)
            return null;
        const from = root.findUnit(left[2]);
        const to = root.findUnit(m[2]);
        if (!from || !to || from[0] !== to[0])
            return null;
        const amount = root.math(left[1], true);
        if (!amount)
            return null;
        let value;
        if (from[0] === "temp")
            value = root.fromCelsius(root.toCelsius(amount.value, from[1]), to[1]);
        else
            value = amount.value * from[1] / to[1];
        if (!isFinite(value))
            return null;
        return {
            expr: text,
            value: value,
            text: root.format(value, 8) + " " + to[2]
        };
    }

    function evaluate(src) {
        return root.convert(src) || root.math(src, false);
    }

    // plain: a lone number is a fine result (the amount of a conversion)
    function math(src, plain) {
        const text = String(src).trim();
        if (text === "")
            return null;
        const tokens = root.tokenize(text);
        if (!tokens || tokens.length === 0)
            return null;

        let pos = 0;
        // a plain number or constant alone is not a calculation
        let sawOperation = false;
        let failed = false;

        function peek(o) {
            return pos < tokens.length ? tokens[pos] : null;
        }
        function isOp(tok, v) {
            return tok !== null && tok.t === "op" && tok.v === v;
        }
        function startsOperand(tok) {
            return tok !== null && (tok.t === "num" || tok.t === "id" || isOp(tok, "("));
        }
        function fail() {
            failed = true;
            return 0;
        }

        function expr() {
            let v = term();
            while (!failed && (isOp(peek(), "+") || isOp(peek(), "-"))) {
                const op = tokens[pos++].v;
                const r = term();
                v = op === "+" ? v + r : v - r;
                sawOperation = true;
            }
            return v;
        }

        function term() {
            let v = unary();
            while (!failed && (isOp(peek(), "*") || isOp(peek(), "/") || isOp(peek(), "%"))) {
                const op = tokens[pos++].v;
                const r = unary();
                v = op === "*" ? v * r : op === "/" ? v / r : v % r;
                sawOperation = true;
            }
            return v;
        }

        function unary() {
            if (isOp(peek(), "-")) {
                pos++;
                sawOperation = true;
                return -unary();
            }
            if (isOp(peek(), "+")) {
                pos++;
                return unary();
            }
            return power();
        }

        // 2^3^2 is 2^(3^2); -2^2 is -(2^2)
        function power() {
            const base = postfix();
            if (!failed && isOp(peek(), "^")) {
                pos++;
                sawOperation = true;
                return Math.pow(base, unary());
            }
            return base;
        }

        // 50% is 0.5, while 7 % 3 is a remainder: a % with no operand after it is a percentage
        function postfix() {
            let v = primary();
            while (!failed && isOp(peek(), "%") && !startsOperand(pos + 1 < tokens.length ? tokens[pos + 1] : null)) {
                pos++;
                sawOperation = true;
                v = v / 100;
            }
            return v;
        }

        function primary() {
            const tok = peek();
            if (tok === null)
                return fail();
            if (tok.t === "num") {
                pos++;
                return tok.v;
            }
            if (isOp(tok, "(")) {
                pos++;
                sawOperation = true;
                const v = expr();
                if (!isOp(peek(), ")"))
                    return fail();
                pos++;
                return v;
            }
            if (tok.t === "id") {
                pos++;
                if (tok.v in root.constants && !isOp(peek(), "("))
                    return root.constants[tok.v];
                const fn = root.functions[tok.v];
                if (!fn || !isOp(peek(), "("))
                    return fail();
                pos++;
                sawOperation = true;
                const args = [];
                if (!isOp(peek(), ")")) {
                    args.push(expr());
                    while (!failed && isOp(peek(), ",")) {
                        pos++;
                        args.push(expr());
                    }
                }
                if (failed || !isOp(peek(), ")"))
                    return fail();
                pos++;
                return fn.apply(null, args);
            }
            return fail();
        }

        const value = expr();
        if (failed || pos !== tokens.length || (!plain && !sawOperation) || typeof value !== "number" || !isFinite(value))
            return null;
        return {
            expr: text,
            value: value,
            text: root.format(value)
        };
    }
}
