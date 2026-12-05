BEGIN {
	fname = ENVIRON["CSTYLE_FILE"]
	mode = ENVIRON["CSTYLE_MODE"]
	strict = ENVIRON["CSTYLE_STRICT"] + 0
	errs_only = ENVIRON["CSTYLE_ERRS_ONLY"] + 0
	missing_nl = ENVIRON["CSTYLE_MISSING_NL"] + 0

	errors = 0
	warnings = 0

	in_block_comment = 0
	in_macro = 0
	macro_start = 0
	macro_name = ""
	macro_is_func = 0
	macro_lines = 0
	macro_body = ""
	macro_has_semi = 0

	brace_depth = 0
	in_func = 0
	func_start = 0
	func_name = ""
	func_ret_void = 0
	func_is_static = 0
	func_body_lines = 0
	func_locals = 0
	func_decl_zone = 1
	func_saw_decl = 0
	func_prev_was_decl = 0
	func_prev_was_label = 0
	func_last_stmt = ""
	func_last_stmt_line = 0
	func_last_stmt_tabs = 0
	func_last_stmt_after_label = 0
	func_va_starts = 0
	func_va_ends = 0
	func_has_switch = 0
	func_has_non_switch_ctrl = 0
	func_deep_reported = 0

	in_struct = 0
	struct_depth = 0
	in_enum = 0
	enum_depth = 0
	in_data_init = 0
	data_init_depth = 0

	cur_section = 0
	seen_main = 0
	saw_sys_inc = 0
	saw_loc_inc = 0
	prev_sys_inc = ""
	prev_loc_inc = ""
	prev_inc_kind = ""

	blank_streak = 0
	prev_nonblank_line = 0
	prev_nonblank_code = ""
	prev_nonblank_raw = ""
	prev_nonblank_tabs = 0
	prev_line_blank = 0
	prev_ended_str = 0
	prev_top_kind = ""
	prev_was_func_end = 0
	prev_was_header_ifndef = 0
	header_ifndef_name = ""
	first_nonblank_seen = 0
	prev_was_getopt_loop = 0

	in_hdr_func = 0
	hdr_func_static_inline = 0
	hdr_func_start = 0
	hdr_func_lines = 0

	sw_depth = 0
	ctrl_depth = 0
	pending_unbraced_ctrl = 0
	pending_unbraced_tabs = 0
	pending_unbraced_kind = ""
	pending_unbraced_line = 0
	pending_unbraced_is_if = 0

	init_keywords()
}

function init_keywords() {
	kw["auto"] = 1; kw["break"] = 1; kw["case"] = 1; kw["char"] = 1
	kw["const"] = 1; kw["continue"] = 1; kw["default"] = 1; kw["do"] = 1
	kw["double"] = 1; kw["else"] = 1; kw["enum"] = 1; kw["extern"] = 1
	kw["float"] = 1; kw["for"] = 1; kw["goto"] = 1; kw["if"] = 1
	kw["inline"] = 1; kw["int"] = 1; kw["long"] = 1; kw["register"] = 1
	kw["restrict"] = 1; kw["return"] = 1; kw["short"] = 1; kw["signed"] = 1
	kw["sizeof"] = 1; kw["static"] = 1; kw["struct"] = 1; kw["switch"] = 1
	kw["typedef"] = 1; kw["union"] = 1; kw["unsigned"] = 1; kw["void"] = 1
	kw["volatile"] = 1; kw["while"] = 1; kw["_Bool"] = 1
	kw["defined"] = 1; kw["typeof"] = 1; kw["__typeof__"] = 1

	c99_predef["__FILE__"] = 1
	c99_predef["__LINE__"] = 1
	c99_predef["__func__"] = 1
	c99_predef["__VA_ARGS__"] = 1
	c99_predef["__DATE__"] = 1
	c99_predef["__TIME__"] = 1
	c99_predef["__STDC__"] = 1
	c99_predef["__STDC_VERSION__"] = 1
	c99_predef["__STDC_HOSTED__"] = 1

	bad_names["foo"] = 1; bad_names["bar"] = 1; bad_names["baz"] = 1
	bad_names["qux"] = 1; bad_names["tmp1"] = 1; bad_names["tmp2"] = 1
	bad_names["tmp3"] = 1

	sec_names[1] = "_GNU_SOURCE"
	sec_names[2] = "system #include"
	sec_names[3] = "local #include"
	sec_names[4] = "macros"
	sec_names[5] = "types"
	sec_names[6] = "forward declarations"
	sec_names[7] = "globals"
	sec_names[8] = "functions"
}

function clear_arr(a,   k) {
	for (k in a)
		delete a[k]
}

function emit_err(ln, sec, msg) {
	errors++
	printf "%s:%d: error: [§%s] %s\n", fname, ln, sec, msg
}

function emit_warn(ln, sec, msg) {
	warnings++
	if (!errs_only)
		printf "%s:%d: warning: [§%s] %s\n", fname, ln, sec, msg
}

function has_word(s, w) {
	return match(s, "(^|[^A-Za-z0-9_])" w "([^A-Za-z0-9_]|$)") > 0
}

function trim(s) {
	sub(/^[ \t]+/, "", s)
	sub(/[ \t]+$/, "", s)
	return s
}

function count_char(s, ch,   i, n, c) {
	n = 0
	for (i = 1; i <= length(s); i++) {
		c = substr(s, i, 1)
		if (c == ch)
			n++
	}
	return n
}

function scan_line(raw,   i, n, c, nc, out, in_str, in_chr, esc, saw_cmt) {
	out = ""
	in_str = 0
	in_chr = 0
	esc = 0
	saw_cmt = 0
	n = length(raw)
	i = 1
	while (i <= n) {
		c = substr(raw, i, 1)
		nc = (i < n) ? substr(raw, i + 1, 1) : ""

		if (in_block_comment) {
			if (c == "*" && nc == "/") {
				in_block_comment = 0
				out = out " "
				i += 2
				continue
			}
			i++
			continue
		}

		if (in_str) {
			if (esc) {
				esc = 0
			} else if (c == "\\") {
				esc = 1
			} else if (c == "\"") {
				in_str = 0
				out = out "\""
			}
			i++
			continue
		}

		if (in_chr) {
			if (esc) {
				esc = 0
			} else if (c == "\\") {
				esc = 1
			} else if (c == "'") {
				in_chr = 0
				out = out "'"
			}
			i++
			continue
		}

		if (c == "/" && nc == "/") {
			if (!saw_cmt) {
				emit_err(NR, "14.1", "comments are forbidden in .c and .h files")
				saw_cmt = 1
			}
			break
		}
		if (c == "/" && nc == "*") {
			if (!saw_cmt) {
				emit_err(NR, "14.1", "comments are forbidden in .c and .h files")
				saw_cmt = 1
			}
			in_block_comment = 1
			out = out " "
			i += 2
			continue
		}
		if (c == "*" && nc == "/") {
			if (!saw_cmt) {
				emit_err(NR, "14.1", "comments are forbidden in .c and .h files")
				saw_cmt = 1
			}
			out = out " "
			i += 2
			continue
		}
		if (c == "\"") {
			in_str = 1
			out = out "\""
			i++
			continue
		}
		if (c == "'") {
			in_chr = 1
			out = out "'"
			i++
			continue
		}

		out = out c
		i++
	}
	return out
}

function check_macro_finish(end_line,   tmp, idx, rest, tok, p) {
	if (macro_body ~ /while[ \t]*\([ \t]*0[ \t]*\)[ \t]*;/)
		emit_err(end_line, "12.4", "do { ... } while (0) macro must not end with a semicolon")

	if (macro_has_semi && !(macro_body ~ /^[ \t]*do[ \t]*\{.*while[ \t]*\([ \t]*0[ \t]*\)[ \t]*$/)) {
		if (!(macro_body ~ /^[ \t]*\{/) && !(macro_body ~ /^[ \t]*typedef[ \t]+/))
			emit_err(macro_start, "12.4", "multi-statement macro must be wrapped in do { ... } while (0)")
	}

	if (has_word(macro_body, "return") || has_word(macro_body, "goto") || has_word(macro_body, "break") || has_word(macro_body, "continue"))
		emit_err(macro_start, "12.5", "macro must not affect control flow (return/goto/break/continue)")

	tmp = macro_body
	while (match(tmp, /(^|[^A-Za-z0-9_])__[A-Za-z0-9_]+/)) {
		tok = substr(tmp, RSTART, RLENGTH)
		sub(/^[^_]+/, "", tok)
		if (!(tok in c99_predef) && tok != "__attribute__" && tok != "__typeof__" && tok != "__asm__" && !(tok ~ /^__builtin_/))
			emit_err(macro_start, "12.5", "macro must not use reserved __-prefixed identifier '" tok "'")
		tmp = substr(tmp, RSTART + RLENGTH)
	}

	if (macro_is_func) {
		if (macro_name !~ /^[A-Z][A-Z0-9_]*$/)
			emit_err(macro_start, "12.6", "function-like macro '" macro_name "' must be ALL_CAPS")
	} else {
		if (macro_name != "_GNU_SOURCE" && macro_name != "" && macro_name !~ /^[A-Z][A-Z0-9_]*$/)
			emit_warn(macro_start, "12.1", "macro name '" macro_name "' should be ALL_CAPS")
		if (macro_lines == 1 && macro_name != "_GNU_SOURCE")
			check_macro_parens(macro_start, macro_body)
	}

	in_macro = 0
	macro_name = ""
	macro_is_func = 0
	macro_lines = 0
	macro_body = ""
	macro_has_semi = 0
}

function check_macro_parens(ln, body,   t, i, d, c, nc, prevc) {
	t = trim(body)
	if (t == "" || substr(t, 1, 1) == "{" || substr(t, 1, 1) == "\"")
		return
	if (t ~ /^typedef[ \t]/)
		return
	if (t ~ /^-[0-9A-Za-z_]+$/ || t ~ /^~[0-9A-Za-z_]+$/)
		return
	d = 0
	for (i = 1; i <= length(t); i++) {
		c = substr(t, i, 1)
		nc = (i < length(t)) ? substr(t, i + 1, 1) : ""
		prevc = (i > 1) ? substr(t, i - 1, 1) : ""
		if (c == "(") {
			d++
		} else if (c == ")") {
			d--
		} else if (d == 0) {
			if ((c == "+" || c == "-" || c == "*" || c == "/" || c == "%" || c == "|" || c == "&" || c == "^" || c == "<" || c == ">") && prevc == " ") {
				emit_warn(ln, "12.2", "parenthesize compound constant macro expression")
				return
			}
		}
	}
}

function check_section_order(sec_id, ln) {
	if (mode != "c")
		return
	if (sec_id < cur_section)
		emit_warn(ln, "3.1", "section out of order: " sec_names[sec_id] " after " sec_names[cur_section])
	else
		cur_section = sec_id
}

function is_type_starter(s,   first) {
	if (s ~ /^(const|volatile|static|extern|unsigned|signed|short|long|int|char|void|float|double|struct|enum|union|size_t|ssize_t|ptrdiff_t|intptr_t|uintptr_t|off_t|pid_t|uid_t|gid_t|time_t|mode_t|socklen_t|sig_atomic_t|FILE|DIR|va_list)[ \t*]+/)
		return 1
	if (s ~ /^(const[ \t]+|volatile[ \t]+|static[ \t]+|extern[ \t]+)*[a-z][a-z0-9_]*_t[ \t*]+/)
		return 1
	if (match(s, /^(const[ \t]+|volatile[ \t]+|static[ \t]+|extern[ \t]+)*[A-Z][A-Za-z0-9_]*[ \t]+\*?[a-z_][A-Za-z0-9_]*([ \t]*(\[|,|;|=))/))
		return 1
	return 0
}

function strip_brackets(s,   out, i, d, c) {
	out = ""
	d = 0
	for (i = 1; i <= length(s); i++) {
		c = substr(s, i, 1)
		if (c == "[") {
			d++
		} else if (c == "]") {
			if (d > 0)
				d--
		} else if (d == 0) {
			out = out c
		}
	}
	return out
}

function is_local_decl(t,   lhs) {
	if (t == "" || substr(t, 1, 1) == "#")
		return 0
	if (t ~ /^(return|goto|break|continue|if|else|for|while|do|switch|case|default)[ \t(;:]/)
		return 0
	if (t ~ /^[A-Za-z_][A-Za-z0-9_]*[ \t]*:/)
		return 0
	if (t ~ /^[A-Za-z_][A-Za-z0-9_]*[ \t]*\(/)
		return 0
	if (!(t ~ /;[ \t]*$/))
		return 0
	if (t ~ /^(typedef|struct[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]*\{|enum[ \t]*\{)/)
		return 0
	if (!is_type_starter(t))
		return 0
	lhs = t
	sub(/=.*$/, "", lhs)
	lhs = strip_brackets(lhs)
	if (lhs ~ /\(/ && !(lhs ~ /\(\*[A-Za-z_]/))
		return 0
	return 1
}

function count_declarators(t,   lhs, i, d, c, cnt) {
	lhs = t
	sub(/;[ \t]*$/, "", lhs)
	cnt = 1
	d = 0
	for (i = 1; i <= length(lhs); i++) {
		c = substr(lhs, i, 1)
		if (c == "(" || c == "{" || c == "[")
			d++
		else if (c == ")" || c == "}" || c == "]")
			d--
		else if (c == "," && d == 0)
			cnt++
	}
	return cnt
}

function check_reserved_ext_name(name, ln) {
	if (name == "" || name == "main")
		return
	if (name ~ /^_/ || name ~ /^str[a-z]/ || name ~ /^mem[a-z]/ || name ~ /^is[a-z]/ || name ~ /^to[a-z]/ || name ~ /^E[A-Z0-9]/)
		emit_warn(ln, "13.6", "externally visible name '" name "' uses reserved C99/glibc prefix")
}

function check_header_param_names(ln, params,   n, i, parts, p, last) {
	p = trim(params)
	if (p == "" || p == "void")
		return
	n = split(p, parts, ",")
	for (i = 1; i <= n; i++) {
		last = trim(parts[i])
		if (last == "" || last == "..." || last == "void")
			continue
		if (last ~ /\(\*[A-Za-z_][A-Za-z0-9_]*\)/)
			continue
		if (last ~ /\*$/) {
			emit_warn(ln, "4.5", "include parameter names in header function declarations")
			return
		}
		if (last ~ /^(const |volatile |unsigned |signed |short |long )*(int|char|short|long|float|double|void|size_t|ssize_t|uint8_t|uint16_t|uint32_t|uint64_t|int8_t|int16_t|int32_t|int64_t)$/) {
			emit_warn(ln, "4.5", "include parameter names in header function declarations")
			return
		}
		if (last ~ /^(const |volatile )*(struct|enum|union)[ \t]+[A-Za-z_][A-Za-z0-9_]*$/) {
			emit_warn(ln, "4.5", "include parameter names in header function declarations")
			return
		}
	}
}

function check_getopt_str(ln, raw_line,   s, opts, i, ch, prev, cur_lo, prev_lo) {
	if (!match(raw_line, /getopt[ \t]*\([^,]*,[^,]*,[ \t]*"[^"]*"/))
		return
	s = substr(raw_line, RSTART, RLENGTH)
	sub(/^[^"]*"/, "", s)
	sub(/"$/, "", s)
	opts = s
	if (substr(opts, 1, 1) == ":" || substr(opts, 1, 1) == "+" || substr(opts, 1, 1) == "-")
		opts = substr(opts, 2)
	prev = ""
	prev_lo = ""
	for (i = 1; i <= length(opts); i++) {
		ch = substr(opts, i, 1)
		if (ch == ":")
			continue
		cur_lo = tolower(ch)
		if (prev != "") {
			if (cur_lo < prev_lo || (cur_lo == prev_lo && ch < prev)) {
				emit_warn(ln, "17.7", "getopt option string \"" s "\" is not sorted alphabetically")
				return
			}
		}
		prev = ch
		prev_lo = cur_lo
	}
}

function check_spacing_and_ops(ln, t, raw_t,   tmp, idx, before, after, ident, inner, parts, np, k) {
	if (t == "" || substr(t, 1, 1) == "#")
		return

	if (t ~ /(^|[^A-Za-z0-9_])(if|for|while|switch|return)\(/)
		emit_err(ln, "9.1", "put one space after control keyword before '('")
	if (t ~ /(^|[^A-Za-z0-9_])(else|do)\{/)
		emit_err(ln, "9.1", "put one space after control keyword before '{'")
	if (t ~ /(^|[^A-Za-z0-9_])(if|for|while|switch)  +\(/)
		emit_err(ln, "9.1", "put a single space after control keyword")

	if (t ~ /\( / || t ~ /\[ /)
		emit_err(ln, "9.2", "no space after '(' or '['")
	if (t ~ / \)/ || t ~ / \]/)
		emit_err(ln, "9.2", "no space before ')' or ']'")
	if (t ~ /,[^ \t]/ && !(t ~ /,\)$/))
		emit_err(ln, "9.2", "put one space after ','")

	if (match(t, /(^|[^A-Za-z0-9_])for \(/)) {
		tmp = substr(t, RSTART + RLENGTH)
		if (match(tmp, /;[^ \t;)]/))
			emit_err(ln, "9.2", "put one space after ';' in for header")
	}

	if (t ~ /(^|[^A-Za-z0-9_])sizeof[ \t]+\(/)
		emit_err(ln, "9.3", "no space between sizeof and '('")
	if (t ~ /(^|[^A-Za-z0-9_])sizeof[ \t]+[^\(]/)
		emit_err(ln, "9.3", "write sizeof with parentheses")

	if (match(t, /(^|[=(\[,?:!~&|+-][ \t]*|return[ \t]+)\((const |volatile |unsigned |signed |short |long |struct [A-Za-z_][A-Za-z0-9_]* )*(void|char|short|int|long|float|double|size_t|ssize_t|ptrdiff_t|intptr_t|uintptr_t|pid_t|uid_t|gid_t|time_t|uint8_t|uint16_t|uint32_t|uint64_t|int8_t|int16_t|int32_t|int64_t)( \*+)?\) [A-Za-z0-9_(&*!~+-]/))
		emit_err(ln, "9.3", "no space between type cast and its operand")

	tmp = t
	while (match(tmp, /[A-Za-z_][A-Za-z0-9_]* +\(/)) {
		ident = substr(tmp, RSTART, RLENGTH)
		sub(/ +\($/, "", ident)
		after = substr(tmp, RSTART + RLENGTH)
		before = substr(tmp, 1, RSTART - 1)
		if (!(ident in kw) && !(after ~ /^\*/)) {
			if (!(before ~ /(typedef|struct|enum|union)[ \t]+$/)) {
				emit_err(ln, "7.4", "no space between function name '" ident "' and '('")
				break
			}
		}
		tmp = substr(tmp, RSTART + RLENGTH)
	}

	if (t ~ / ->/ || t ~ /-> /)
		emit_err(ln, "9.4", "no space around '->'")
	if (t ~ /[A-Za-z0-9_\)\]] \./ || t ~ /\. [A-Za-z_]/)
		emit_err(ln, "9.4", "no space around '.'")
	if (t ~ /(^|[\(\[=,&|?: \t])[!~] [A-Za-z0-9_\(\*]/)
		emit_err(ln, "9.4", "no space after unary prefix operator")
	if (t ~ /[A-Za-z0-9_\]\)] (\+\+|--)/)
		emit_err(ln, "9.4", "no space before postfix '++' or '--'")

	if (t ~ /[^ \t](==|!=|<=|>=|&&|\|\||<<=|>>=|\+=|-=|\*=|\/=|%=|&=|\|=|\^=|<<|>>)/ || t ~ /(==|!=|<=|>=|&&|\|\||<<=|>>=|\+=|-=|\*=|\/=|%=|&=|\|=|\^=|<<|>>)[^ \t]/)
		emit_err(ln, "9.4", "put one space around binary operator")

	tmp = t
	gsub(/(==|!=|<=|>=|<<=|>>=|\+=|-=|\*=|\/=|%=|&=|\|=|\^=)/, "  ", tmp)
	if (tmp ~ /[^ \t]=/ || tmp ~ /=[^ \t]/)
		emit_err(ln, "9.4", "put one space around '='")

	if (t ~ /[^ \t]\?/ || t ~ /\?[^ \t]/)
		emit_err(ln, "9.4", "put one space around '?'")
}

function check_banned_constructs(ln, t, raw_line,   tmp, before_t) {
	if (t == "")
		return

	if (has_word(t, "__attribute__") || has_word(t, "__attribute"))
		emit_err(ln, "2.1", "compiler extension __attribute__ is forbidden")
	if (has_word(t, "typeof") || has_word(t, "__typeof__") || has_word(t, "__typeof"))
		emit_err(ln, "2.1", "compiler extension typeof is forbidden")
	if (t ~ /\(\{/)
		emit_err(ln, "2.1", "GNU statement expressions ({ ... }) are forbidden")
	if (t ~ /(^|[^A-Za-z0-9_])__builtin_[A-Za-z0-9_]+/)
		emit_err(ln, "2.1", "__builtin_ calls are forbidden")
	if (has_word(t, "__maybe_unused") || has_word(t, "__dead") || has_word(t, "__BEGIN_DECLS") || has_word(t, "__END_DECLS") || has_word(t, "fallthrough"))
		emit_err(ln, "2.1", "compiler extension pseudo-keyword is forbidden")
	if (t ~ /(^|[^A-Za-z0-9_])(__asm__|__asm|asm)[ \t]*(volatile[ \t]*)?\(/)
		emit_err(ln, "2.5", "inline assembly is forbidden in .c/.h files")
	if (has_word(t, "register"))
		emit_err(ln, "2.4", "do not use the register storage class specifier")

	if (t ~ /^(typedef[ \t]+.*|static[ \t]+|const[ \t]+|volatile[ \t]+|extern[ \t]+)*(u8|u16|u32|u64|s8|s16|s32|s64|i8|i16|i32|i64)[ \t*]+[A-Za-z_]/ || t ~ /[(,][ \t]*(const[ \t]+)?(u8|u16|u32|u64|s8|s16|s32|s64|i8|i16|i32|i64)([ \t]*\*|[ \t]+[A-Za-z_]|[ \t]*\))/)
		emit_err(ln, "2.1", "custom integer aliases (u8..u64) are forbidden; use <stdint.h>")

	if (has_word(t, "bool") || has_word(t, "_Bool"))
		emit_err(ln, "11.5", "do not use bool or _Bool; use standard integer types")

	if (mode == "c" && has_word(t, "inline"))
		emit_err(ln, "12.3", "never write inline in a .c file")

	if (match(t, /(^|[^A-Za-z0-9_])unsigned([^A-Za-z0-9_]|$)/)) {
		tmp = substr(t, RSTART + RLENGTH - 1)
		if (substr(tmp, 1, 1) ~ /[A-Za-z0-9_]/)
			tmp = ""
		if (!(tmp ~ /^[ \t]+(int|char|short|long)([^A-Za-z0-9_]|$)/))
			emit_err(ln, "8.6", "write 'unsigned int', never bare 'unsigned'")
	}

	if (t ~ /\([ \t]*void[ \t]*\*[ \t]*\)[ \t]*0([^0-9A-Za-z_]|$)/)
		emit_warn(ln, "8.7", "write NULL instead of (void *)0")

	if (has_word(t, "getopt_long") || has_word(t, "getopt_long_only"))
		emit_err(ln, "17.7", "use getopt(3), not getopt_long")
	if (t ~ /(^|[^A-Za-z0-9_])(atoi|atol|atoll)[ \t]*\(/)
		emit_err(ln, "17.7", "do not use atoi/atol/atoll; use strtol/strtoul")

	if (t ~ /\([A-Za-z0-9_ \t*]+\)[ \t]*(malloc|calloc|realloc|reallocarray)[ \t]*\(/) {
		if (!(t ~ /(if|while|for)[ \t]*\([^)]*\)[ \t]*(malloc|calloc|realloc|reallocarray)/))
			emit_err(ln, "15.1", "never cast the return value of malloc/calloc/realloc/reallocarray")
	}

	if (t ~ /(malloc|calloc|realloc|reallocarray)[ \t]*\([^;]*sizeof\((struct |union |enum |unsigned |signed |const )*(char|short|int|long|float|double|size_t|ssize_t|uint8_t|uint16_t|uint32_t|uint64_t|int8_t|int16_t|int32_t|int64_t|[A-Za-z_][A-Za-z0-9_]*[ \t]*\*)\)/)
		emit_warn(ln, "15.1", "size allocations from dereferenced pointer sizeof(*p), not type name")

	if (t ~ /(==|!=)[ \t]*NULL([^A-Za-z0-9_]|$)/ || t ~ /(^|[^A-Za-z0-9_])NULL[ \t]*(==|!=)/)
		emit_warn(ln, "16.2", "use !p or p instead of explicit == NULL / != NULL")

	if (t ~ /\)[ \t]*(==|!=)[ \t]*-1([^0-9A-Za-z_]|$)/ || t ~ /(^|[^0-9A-Za-z_])-1[ \t]*(==|!=)[ \t]*[A-Za-z_][A-Za-z0-9_]*\(/)
		emit_err(ln, "16.3", "test error return with < 0 instead of == -1 / != -1")
	else if (t ~ /^(if|while) \(.*(==|!=) -1([^0-9A-Za-z_]|$)/)
		emit_warn(ln, "16.3", "prefer < 0 over == -1 / != -1 for error checks")

	if (t ~ /(^|[\(, \t])(const |volatile |static |extern |unsigned |signed |short |long |struct [A-Za-z_][A-Za-z0-9_]* |enum [A-Za-z_][A-Za-z0-9_]* |union [A-Za-z_][A-Za-z0-9_]* )*(void|char|short|int|long|float|double|size_t|ssize_t|FILE|DIR|uint8_t|uint16_t|uint32_t|uint64_t|int8_t|int16_t|int32_t|int64_t)\*+ [A-Za-z_]/)
		emit_err(ln, "8.2", "bind '*' to the variable or function name, not the type")
	if (t ~ /(^|[\(, \t])(struct|enum|union) [A-Za-z_][A-Za-z0-9_]*\*+ [A-Za-z_]/)
		emit_err(ln, "8.2", "bind '*' to the variable or function name, not the type")
}

function check_typedef_and_types(ln, t,   rest, tag, alias, stname) {
	if (t ~ /^typedef[ \t]+/) {
		if (t ~ /^typedef[ \t]+char[ \t]+static_assert_/)
			return
		if (t ~ /_t[ \t]*;[ \t]*$/)
			emit_err(ln, "11.1", "do not name user-defined types with a _t suffix")

		if (t ~ /^typedef[ \t]+struct[ \t]+/) {
			if (t ~ /\{/) {
				emit_err(ln, "11.3", "use typedef only for opaque struct declarations (typedef struct Name Name;)")
			} else if (t ~ /\*/) {
				emit_err(ln, "11.2", "do not typedef pointer types")
			} else if (match(t, /^typedef[ \t]+struct[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]*;$/)) {
				rest = t
				sub(/^typedef[ \t]+struct[ \t]+/, "", rest)
				sub(/[ \t]*;$/, "", rest)
				split(rest, parts, /[ \t]+/)
				tag = parts[1]
				alias = parts[2]
				if (tag != alias)
					emit_err(ln, "11.3", "opaque typedef '" alias "' must match its struct tag '" tag "'")
				if (alias !~ /^[A-Z][A-Za-z0-9]*$/)
					emit_err(ln, "11.3", "opaque struct typedef '" alias "' must use CamelCase")
				opaque_tags[tag] = 1
			}
			return
		}

		if (t ~ /^typedef[ \t]+(enum|union)[ \t]+/) {
			emit_err(ln, "11.3", "use typedef only for opaque struct types")
			return
		}

		if (t ~ /\(\*/ && t ~ /\)[ \t]*\(/)
			return
		emit_err(ln, "11.2", "do not typedef builtin integer, floating-point, or pointer types")
		return
	}

	if (match(t, /^(struct|enum|union)[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]*(\{|;)/)) {
		rest = substr(t, RSTART, RLENGTH)
		sub(/^(struct|enum|union)[ \t]+/, "", rest)
		sub(/[ \t]*(\{|;)$/, "", rest)
		if (rest ~ /_t$/)
			emit_err(ln, "11.1", "do not name user-defined type '" rest "' with a _t suffix")
		if (t ~ /^struct[ \t]+/ && !(rest in opaque_tags)) {
			if (rest !~ /^[a-z][a-z0-9_]*$/)
				emit_warn(ln, "11.4", "transparent struct tag '" rest "' should use lowercase snake_case")
		}
	}
}

function finish_function(end_line) {
	if (func_ret_void && func_last_stmt == "return;" && func_last_stmt_tabs == 1 && !func_last_stmt_after_label)
		emit_err(func_last_stmt_line, "7.4", "omit trailing return; at the end of a void function")

	if (func_va_starts > 0 && func_va_ends < func_va_starts)
		emit_err(func_start, "7.9", "va_start without matching va_end in function '" func_name "'")

	if (func_body_lines > 48 && !(func_has_switch && !func_has_non_switch_ctrl))
		emit_warn(func_start, "7.5", "function '" func_name "' body is " func_body_lines " lines (target <= 48)")

	if (func_locals > 10)
		emit_warn(func_start, "7.5", "function '" func_name "' declares " func_locals " local variables (target <= 10)")

	in_func = 0
	func_name = ""
	func_ret_void = 0
	func_is_static = 0
	func_body_lines = 0
	func_locals = 0
	func_decl_zone = 1
	func_saw_decl = 0
	func_prev_was_decl = 0
	func_prev_was_label = 0
	func_last_stmt = ""
	func_last_stmt_line = 0
	func_last_stmt_tabs = 0
	func_last_stmt_after_label = 0
	func_va_starts = 0
	func_va_ends = 0
	func_has_switch = 0
	func_has_non_switch_ctrl = 0
	func_deep_reported = 0
	clear_arr(func_labels)
	prev_was_func_end = 1
}

function check_statements_per_line(ln, t,   s, rest) {
	if (t == "" || substr(t, 1, 1) == "#")
		return
	if (t ~ /^for \(/) {
		s = t
		sub(/^for \([^;]*;[^;]*;[^)]*\)/, "", s)
	} else {
		s = t
	}
	if (match(s, /;[ \t]*[^ \t}]/)) {
		rest = substr(s, RSTART + 1)
		if (trim(rest) != "")
			emit_err(ln, "5.5", "put one statement per line")
	}

	s = t
	gsub(/(==|!=|<=|>=|\+=|-=|\*=|\/=|%=|&=|\|=|\^=|<<=|>>=)/, "  ", s)
	if (s ~ /[A-Za-z0-9_\]\)] = [A-Za-z_][A-Za-z0-9_.\->\[\]]* = /) {
		if (!is_local_decl(t) && !(t ~ /^for \(/))
			emit_err(ln, "5.5", "do not chain assignments")
	}
}

function start_function_tracking(name, ret_line, start_ln) {
	in_func = 1
	func_start = start_ln
	func_name = name
	func_is_static = has_word(ret_line, "static")
	func_ret_void = (has_word(ret_line, "void") && !(ret_line ~ /\*/)) ? 1 : 0
	func_body_lines = 0
	func_locals = 0
	func_decl_zone = 1
	func_saw_decl = 0
	func_prev_was_decl = 0
	func_prev_was_label = 0
	func_last_stmt = ""
	func_last_stmt_line = 0
	func_last_stmt_tabs = 0
	func_last_stmt_after_label = 0
	func_va_starts = 0
	func_va_ends = 0
	func_has_switch = 0
	func_has_non_switch_ctrl = 0
	func_deep_reported = 0
	clear_arr(func_labels)

	if (name != "") {
		if (name !~ /^[a-z][a-z0-9_]*$/)
			emit_warn(start_ln, "13.1", "function name '" name "' should use lowercase snake_case")
		if (name in bad_names)
			emit_warn(start_ln, "13.2", "forbidden placeholder function name '" name "'")
		if (!func_is_static)
			check_reserved_ext_name(name, start_ln)
		if (seen_main)
			emit_warn(start_ln, "3.1", "main must be the last function definition in the file")
		if (name == "main")
			seen_main = 1
	}
}

function check_switch_case_order(ln, ch,   cur_lo, prev_lo, prev_ch) {
	if (!sw_is_getopt[sw_depth])
		return
	prev_ch = sw_last_opt[sw_depth]
	cur_lo = tolower(ch)
	if (prev_ch != "") {
		prev_lo = tolower(prev_ch)
		if (cur_lo < prev_lo || (cur_lo == prev_lo && ch < prev_ch))
			emit_warn(ln, "17.7", "getopt switch case '" ch "' is out of alphabetical order")
	}
	sw_last_opt[sw_depth] = ch
}

{
	raw = $0
	if (raw ~ /\r$/) {
		emit_err(NR, "5.4", "CRLF line ending; use LF only")
		sub(/\r$/, "", raw)
	}

	if (raw ~ /[ \t]$/)
		emit_err(NR, "5.4", "trailing whitespace")

	if (mode == "c" && NR == 1) {
		if (raw != "#define _GNU_SOURCE")
			emit_err(1, "2.2", "first line of .c file must be #define _GNU_SOURCE")
		else
			cur_section = 1
	}

	code = scan_line(raw)
	t = trim(code)

	if (t == "" && raw == "") {
		blank_streak++
		if (blank_streak == 2)
			emit_warn(NR, "3.2", "multiple consecutive blank lines")
		if (in_func && func_decl_zone && func_saw_decl) {
			func_decl_zone = 0
			func_prev_was_decl = 0
		}
		if (in_macro) {
			check_macro_finish(NR - 1)
		}
		prev_line_blank = 1
		prev_ended_str = 0
		next
	}
	blank_streak = 0

	# Count leading tabs and leading spaces after tabs
	ntabs = 0
	i = 1
	while (i <= length(raw) && substr(raw, i, 1) == "\t") {
		ntabs++
		i++
	}
	nspaces = 0
	while (i <= length(raw) && substr(raw, i, 1) == " ") {
		nspaces++
		i++
	}
	rest_raw = substr(raw, i)
	code_after_lead = code
	sub(/^\t*/, "", code_after_lead)

	# Multi-line macro continuation handling
	if (in_macro) {
		macro_lines++
		if (raw ~ /\t/)
			emit_err(NR, "12.4", "multi-line macro must indent with four spaces, not tabs")
		if (nspaces > 0 && (nspaces % 4) != 0)
			emit_err(NR, "12.4", "multi-line macro indentation must use multiples of four spaces")
		if (raw ~ /\\$/) {
			if (!(raw ~ /[^ \t] \\$/))
				emit_err(NR, "12.4", "multi-line macro requires one space before trailing backslash")
		}

		seg = code
		sub(/\\$/, "", seg)
		macro_body = macro_body " " seg
		if (seg ~ /;/)
			macro_has_semi = 1

		check_banned_constructs(NR, trim(seg), raw)

		if (!(raw ~ /\\$/))
			check_macro_finish(NR)

		prev_line_blank = 0
		prev_nonblank_line = NR
		prev_nonblank_code = t
		prev_nonblank_raw = raw
		prev_nonblank_tabs = ntabs
		next
	}

	# Whitespace & indentation checks outside multi-line macros
	if (t != "" || raw != "") {
		if (nspaces > 0 && substr(rest_raw, 1, 1) == "\t")
			emit_err(NR, "5.2", "spaces before tab")
		else if (code_after_lead ~ /\t/)
			emit_err(NR, "5.1", "tabs may only appear at the beginning of a line")

		if (ntabs == 0 && nspaces > 0) {
			emit_err(NR, "5.1", "indent with tabs, not spaces")
		} else if (ntabs > 0 && nspaces > 0 && !in_data_init) {
			if (nspaces >= 8)
				emit_err(NR, "5.2", "leading spaces exceed one tab width")
			else if (nspaces != 4)
				emit_err(NR, "5.2", "wrapped continuation line must use tabs plus four spaces")
		}
	}

	# Split string literals across lines (§5.3)
	if (prev_ended_str && t ~ /^""/)
		emit_warn(NR, "5.3", "do not split string literals across lines")

	# Header include guard detection (§4.3)
	if (mode == "h") {
		if (!first_nonblank_seen) {
			first_nonblank_seen = 1
			if (t ~ /^#[ \t]*ifndef[ \t]+[A-Za-z_][A-Za-z0-9_]*$/) {
				prev_was_header_ifndef = 1
				header_ifndef_name = t
				sub(/^#[ \t]*ifndef[ \t]+/, "", header_ifndef_name)
			}
		} else if (prev_was_header_ifndef) {
			prev_was_header_ifndef = 0
			if (t == "#define " header_ifndef_name)
				emit_err(NR - 1, "4.3", "headers must not use include guards")
		}
		if (t ~ /^#[ \t]*pragma[ \t]+once/)
			emit_err(NR, "4.3", "headers must not use #pragma once include guards")
	}

	# Preprocessor directives
	if (t ~ /^#/) {
		if (mode == "c" && in_func && t ~ /^#[ \t]*(if|ifdef|ifndef|elif|else|endif)([^A-Za-z0-9_]|$)/)
			emit_err(NR, "12.9", "keep #if/#ifdef out of .c function bodies")

		if (t ~ /^#[ \t]*include/) {
			if (mode == "h") {
				emit_err(NR, "4.3", "headers must not #include other headers")
			} else if (match(raw, /^#[ \t]*include[ \t]*<[^>]+>/)) {
				inc_path = substr(raw, RSTART, RLENGTH)
				sub(/^[^<]*</, "", inc_path)
				sub(/>$/, "", inc_path)
				inc_key = "<" inc_path ">"
				if (inc_key in seen_inc)
					emit_err(NR, "4.3", "duplicate #include " inc_key)
				seen_inc[inc_key] = 1
				if (inc_path == "stdbool.h")
					emit_err(NR, "11.5", "do not include <stdbool.h>")
				if (saw_loc_inc)
					emit_err(NR, "4.1", "system header " inc_key " must precede local headers")
				else if (saw_sys_inc && inc_path < prev_sys_inc)
					emit_warn(NR, "4.1", "system header " inc_key " out of alphabetical order (after <" prev_sys_inc ">)")
				saw_sys_inc = 1
				prev_sys_inc = inc_path
				prev_inc_kind = "sys"
				check_section_order(2, NR)
			} else if (match(raw, /^#[ \t]*include[ \t]*"[^"]+"/)) {
				inc_path = substr(raw, RSTART, RLENGTH)
				sub(/^[^"]*"/, "", inc_path)
				sub(/"$/, "", inc_path)
				inc_key = "\"" inc_path "\""
				if (inc_key in seen_inc)
					emit_err(NR, "4.3", "duplicate #include " inc_key)
				seen_inc[inc_key] = 1
				if (saw_sys_inc && !saw_loc_inc && !prev_line_blank)
					emit_err(NR, "4.2", "separate local headers from system headers with one blank line")
				if (saw_loc_inc && inc_path < prev_loc_inc)
					emit_err(NR, "4.2", "local header " inc_key " out of alphabetical order (after \"" prev_loc_inc "\")")
				saw_loc_inc = 1
				prev_loc_inc = inc_path
				prev_inc_kind = "loc"
				check_section_order(3, NR)
			}
		} else if (t ~ /^#[ \t]*define[ \t]+/) {
			if (NR > 1 || mode == "h")
				check_section_order(4, NR)

			def_rest = code
			sub(/^#[ \t]*define[ \t]+/, "", def_rest)
			if (match(def_rest, /^[A-Za-z_][A-Za-z0-9_]*/)) {
				macro_name = substr(def_rest, RSTART, RLENGTH)
				after_name = substr(def_rest, RSTART + RLENGTH)
			} else {
				macro_name = ""
				after_name = ""
			}
			macro_is_func = (substr(after_name, 1, 1) == "(") ? 1 : 0
			macro_start = NR
			macro_lines = 1
			seg = after_name
			if (macro_is_func)
				sub(/^\([^)]*\)/, "", seg)
			if (raw ~ /\\$/) {
				if (!(raw ~ /[^ \t] \\$/))
					emit_err(NR, "12.4", "multi-line macro requires one space before trailing backslash")
				sub(/\\$/, "", seg)
				macro_body = seg
				macro_has_semi = (seg ~ /;/) ? 1 : 0
				in_macro = 1
			} else {
				macro_body = seg
				macro_has_semi = (seg ~ /;/) ? 1 : 0
				check_banned_constructs(NR, trim(seg), raw)
				check_macro_finish(NR)
			}
		}

		prev_line_blank = 0
		prev_nonblank_line = NR
		prev_nonblank_code = t
		prev_nonblank_raw = raw
		prev_nonblank_tabs = ntabs
		prev_ended_str = 0
		next
	}

	# Check banned constructs, spacing, and operators on normal code lines
	check_banned_constructs(NR, t, raw)
	check_spacing_and_ops(NR, t, raw)
	check_typedef_and_types(NR, t)

	if (raw ~ /getopt[ \t]*\(/) {
		check_getopt_str(NR, raw)
		prev_was_getopt_loop = 1
	}

	open_braces = count_char(code, "{")
	close_braces = count_char(code, "}")
	old_depth = brace_depth

	# Top-level (brace_depth == 0) analysis
	if (old_depth == 0) {
		# Opening brace of function definition at column 0
		if (t == "{" && ntabs == 0 && nspaces == 0) {
			if (prev_nonblank_code ~ /\)$/) {
				# Verify §7.1: line before '{' must be function name(params) at column 0 without return type on same line
				if (prev_nonblank_tabs > 0)
					emit_err(prev_nonblank_line, "7.1", "function name must start at column 0")
				before_paren = prev_nonblank_code
				sub(/\(.*$/, "", before_paren)
				before_paren = trim(before_paren)
				if (before_paren ~ /[ \t]/ && !(before_paren ~ /^\*+$/))
					emit_err(prev_nonblank_line, "7.1", "put return type on the line above function name")

				fname_tok = before_paren
				sub(/^.*[ \t\*]/, "", fname_tok)
				if (prev_nonblank_code ~ /\([ \t]*\)$/)
					emit_err(prev_nonblank_line, "7.3", "write (void) for zero-parameter functions")

				ret_line = prev_ret_line
				if (before_paren ~ /[ \t]/)
					ret_line = prev_nonblank_code

				if (mode == "h") {
					in_hdr_func = 1
					hdr_func_start = prev_nonblank_line
					hdr_func_lines = 0
					hdr_func_static_inline = (has_word(ret_line, "static") && has_word(ret_line, "inline")) ? 1 : 0
					if (!hdr_func_static_inline)
						emit_err(prev_nonblank_line, "4.6", "headers may only define static inline functions")
				} else {
					check_section_order(8, prev_nonblank_line)
					if (prev_was_func_end && !prev_ret_blank_before)
						emit_warn(prev_ret_line_no, "3.2", "separate adjacent function definitions with one blank line")
					start_function_tracking(fname_tok, ret_line, prev_nonblank_line)
				}
			}
		} else if (t ~ /\)[ \t]*\{$/ && !(t ~ /^(struct|enum|union|typedef)/) && !(t ~ /=[ \t]*\{$/)) {
			# Function definition with opening '{' on the same line (§7.1)
			emit_err(NR, "7.1", "opening brace of function definition must be on its own line at column 0")
			before_paren = t
			sub(/\(.*$/, "", before_paren)
			before_paren = trim(before_paren)
			if (before_paren ~ /[ \t]/)
				emit_err(NR, "7.1", "put return type on the line above function name")
			fname_tok = before_paren
			sub(/^.*[ \t\*]/, "", fname_tok)
			if (t ~ /\([ \t]*\)[ \t]*\{$/)
				emit_err(NR, "7.3", "write (void) for zero-parameter functions")
			ret_line = (before_paren ~ /[ \t]/) ? t : prev_nonblank_code
			if (mode == "h") {
				in_hdr_func = 1
				hdr_func_start = NR
				hdr_func_lines = 0
				hdr_func_static_inline = (has_word(ret_line, "static") && has_word(ret_line, "inline")) ? 1 : 0
				if (!hdr_func_static_inline)
					emit_err(NR, "4.6", "headers may only define static inline functions")
			} else {
				check_section_order(8, NR)
				start_function_tracking(fname_tok, ret_line, NR)
			}
		} else if (t ~ /^enum([ \t]+[A-Za-z_][A-Za-z0-9_]*)?[ \t]*\{/) {
			check_section_order(5, NR)
			if (open_braces > close_braces) {
				in_enum = 1
				enum_depth = old_depth + open_braces - close_braces
			}
		} else if (t ~ /^(struct|union)[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]*\{/) {
			check_section_order(5, NR)
			if (open_braces > close_braces) {
				in_struct = 1
				struct_depth = old_depth + open_braces - close_braces
			}
		} else if (t ~ /^typedef[ \t]+/) {
			check_section_order(5, NR)
		} else if (t ~ /=[ \t]*\{/ && open_braces > close_braces) {
			if (mode == "h") {
				emit_err(NR, "4.6", "headers must not define variables")
			} else {
				check_section_order(7, NR)
			}
			in_data_init = 1
			data_init_depth = old_depth + open_braces - close_braces
		} else if (t ~ /\([^;]*\)[ \t]*;$/ && !(t ~ /=/)) {
			# Top-level function declaration / prototype
			if (t ~ /\([ \t]*\)[ \t]*;$/)
				emit_err(NR, "7.3", "write (void) for zero-parameter functions")
			if (mode == "h") {
				if (t ~ /^extern[ \t]+/)
					emit_err(NR, "4.5", "omit extern on function declarations in headers")
				if (match(t, /\([^)]*\)[ \t]*;$/)) {
					pstr = substr(t, RSTART + 1, RLENGTH - 1)
					sub(/\)[ \t]*;$/, "", pstr)
					check_header_param_names(NR, pstr)
				}
			} else if (!(t ~ /^STATIC_ASSERT\(/)) {
				check_section_order(6, NR)
			}
		} else if (t ~ /;$/ && !(t ~ /^STATIC_ASSERT\(/)) {
			# Top-level variable declaration/definition
			if (mode == "h") {
				if (t ~ /=/) {
					emit_err(NR, "4.6", "headers must not define variables")
				} else if (!(t ~ /^extern[ \t]+/) && !(t ~ /^(struct|enum|union)[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]*;$/)) {
					emit_err(NR, "4.5", "variables declared in a header must use extern")
				}
			} else {
				if (!(t ~ /^(struct|enum|union)[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]*;$/)) {
					check_section_order(7, NR)
					if (count_declarators(t) > 1)
						emit_warn(NR, "8.4", "declare global variables one per line")
					if (!(t ~ /^static[ \t]+/) && !(t ~ /^extern[ \t]+/)) {
						gname = t
						sub(/=.*$/, "", gname)
						sub(/\[.*$/, "", gname)
						sub(/;[ \t]*$/, "", gname)
						gname = trim(gname)
						sub(/^.*[ \t\*]/, "", gname)
						check_reserved_ext_name(gname, NR)
					}
				}
			}
		} else if (!(t ~ /;$/) && !(t ~ /\{$/)) {
			# Candidate return type line (line 1 of a §7.1 function definition)
			if (!(t ~ /\)$/)) {
				prev_ret_line = t
				prev_ret_line_no = NR
				prev_ret_blank_before = prev_line_blank
			}
		}
	} else {
		# Inside braces (old_depth >= 1)

		# Track header static inline function line count (§4.6)
		if (in_hdr_func) {
			if (old_depth == 1 && t == "}") {
				if (hdr_func_static_inline && hdr_func_lines > 3)
					emit_err(hdr_func_start, "4.6", "static inline function in header exceeds 3 lines (" hdr_func_lines " lines)")
				in_hdr_func = 0
			} else {
				hdr_func_lines++
			}
		}

		# Inside struct definition (§8.4, §13.1)
		if (in_struct && old_depth == struct_depth) {
			if (t ~ /;$/ && !(t ~ /^\}/)) {
				if (count_declarators(t) > 1)
					emit_warn(NR, "8.4", "declare struct members one per line")
				mname = t
				sub(/\[.*$/, "", mname)
				sub(/:.*$/, "", mname)
				sub(/;[ \t]*$/, "", mname)
				mname = trim(mname)
				if (!(mname ~ /\(\*/)) {
					sub(/^.*[ \t\*]/, "", mname)
					if (mname != "" && mname !~ /^[a-z][a-z0-9_]*$/)
						emit_warn(NR, "13.1", "struct member '" mname "' should use lowercase snake_case")
				}
			}
		}

		# Inside enum definition (§12.1)
		if (in_enum && old_depth == enum_depth) {
			if (!(t ~ /^\}/)) {
				ename = t
				sub(/=.*$/, "", ename)
				sub(/,.*$/, "", ename)
				ename = trim(ename)
				if (ename != "" && ename !~ /^[A-Z][A-Z0-9_]*$/)
					emit_warn(NR, "12.1", "enum constant '" ename "' should be ALL_CAPS")
			}
		}

		# Inside function body (in_func)
		if (in_func) {
			if (old_depth == 1 && t == "}" && ntabs == 0 && nspaces == 0) {
				finish_function(NR)
			} else {
				func_body_lines++

				# Nesting depth > 3 (§5.6)
				if (!in_data_init && ntabs >= 4) {
					if (!func_deep_reported) {
						emit_warn(NR, "5.6", "indentation exceeds 3 levels; consider flattening function")
						func_deep_reported = 1
					}
				} else if (ntabs <= 3) {
					func_deep_reported = 0
				}

				# Check statements per line and chained assignments (§5.5)
				if (!in_data_init)
					check_statements_per_line(NR, t)

				# Check brace placement (§6.1, §6.2)
				if (t == "{" && prev_nonblank_code ~ /^(if|else|for|while|do|switch)([^A-Za-z0-9_]|$)/)
					emit_err(NR, "6.1", "opening brace must be on the same line as control keyword")
				if (t ~ /^(if|else|for|while|do|switch).*[^ ]\{$/)
					emit_err(NR, "6.1", "place one space before opening brace")
				if (t ~ /^(if|else|for|while|do|switch).*  \{$/)
					emit_err(NR, "6.1", "place a single space before opening brace")

				if (close_braces > 0 && open_braces == 0 && !in_data_init) {
					if (!(t ~ /^\}/))
						emit_err(NR, "6.2", "closing brace must be on its own line")
					if (t ~ /^\}[ \t]*[^ \t]/ && !(t ~ /^\} else($| |\{)/) && !(t ~ /^\} while \(/) && !(t ~ /^\}[;,)]/))
						emit_err(NR, "6.2", "closing brace must be on its own line unless followed by else or while")
				}

				# Empty loop body (§6.4)
				if ((t ~ /^for \(.*\);$/ || (t ~ /^while \(.*\);$/ && !(t ~ /^\} while /))) && !(t ~ /^do /))
					emit_err(NR, "6.4", "use explicit continue; on the next line for an empty loop body")
				if (t == ";" && pending_unbraced_ctrl && (pending_unbraced_kind == "for" || pending_unbraced_kind == "while"))
					emit_err(NR, "6.4", "use explicit continue; instead of bare semicolon for an empty loop body")

				# Check §6.3: unbraced outer control enclosing inner control
				if (pending_unbraced_ctrl) {
					if (ntabs == pending_unbraced_tabs + 1 && t ~ /^(if|for|while|do|switch)([^A-Za-z0-9_]|$)/) {
						if (!(pending_unbraced_kind == "else" && t ~ /^if /))
							emit_warn(pending_unbraced_line, "6.3", "use braces when outer control statement encloses inner control statement")
					}
					pending_unbraced_ctrl = 0
				}

				# Check §6.3: inconsistent if/else brace chaining
				if (t ~ /^\} else$/ || (t ~ /^\} else if \(.*\)$/ && !(t ~ /\{$/)))
					emit_warn(NR, "6.3", "use braces on all branches of an if/else chain when any branch needs braces")
				if (prev_unbraced_if_end && (t ~ /^else \{$/ || t ~ /^else if \(.*\) \{$/))
					emit_warn(NR, "6.3", "use braces on all branches of an if/else chain when any branch needs braces")

				prev_unbraced_if_end = 0

				# Check §6.3: track single-statement braced blocks
				if (ctrl_depth > 0 && old_depth == ctrl_brace_depth[ctrl_depth]) {
					if (t ~ /^\}/) {
						is_chained_else = (t ~ /^\} else/) ? 1 : 0
						if (ctrl_stmt_count[ctrl_depth] == 1 && !ctrl_has_nested[ctrl_depth] && !ctrl_is_chained[ctrl_depth] && !is_chained_else && !ctrl_multiline[ctrl_depth])
							emit_warn(ctrl_start_line[ctrl_depth], "6.3", "single simple one-line statement should not use braces")
						ctrl_depth--
					} else if (t !~ /^[A-Za-z_][A-Za-z0-9_]*:$/) {
						ctrl_stmt_count[ctrl_depth]++
						if (t ~ /^(if|for|while|do|switch)([^A-Za-z0-9_]|$)/)
							ctrl_has_nested[ctrl_depth] = 1
						if (nspaces == 4)
							ctrl_multiline[ctrl_depth] = 1
					}
				}

				# Push braced control block for §6.3 single-statement check
				if (open_braces > close_braces && (t ~ /^(if|for|while) \(.*\) \{$/ || t ~ /^(\} )?else( if \(.*\))? \{$/)) {
					ctrl_depth++
					ctrl_brace_depth[ctrl_depth] = old_depth + open_braces - close_braces
					ctrl_start_line[ctrl_depth] = NR
					ctrl_stmt_count[ctrl_depth] = 0
					ctrl_has_nested[ctrl_depth] = 0
					ctrl_multiline[ctrl_depth] = 0
					ctrl_is_chained[ctrl_depth] = (t ~ /^(\} )?else/) ? 1 : 0
				}

				# Track unbraced control header for next line (§6.3 / §6.4)
				if (open_braces == 0 && !(t ~ /;$/)) {
					if (t ~ /^if \(.*\)$/) {
						pending_unbraced_ctrl = 1
						pending_unbraced_tabs = ntabs
						pending_unbraced_kind = "if"
						pending_unbraced_line = NR
						pending_unbraced_is_if = 1
					} else if (t ~ /^else if \(.*\)$/) {
						pending_unbraced_ctrl = 1
						pending_unbraced_tabs = ntabs
						pending_unbraced_kind = "else_if"
						pending_unbraced_line = NR
						pending_unbraced_is_if = 1
					} else if (t == "else") {
						pending_unbraced_ctrl = 1
						pending_unbraced_tabs = ntabs
						pending_unbraced_kind = "else"
						pending_unbraced_line = NR
						pending_unbraced_is_if = 0
					} else if (t ~ /^for \(.*\)$/) {
						pending_unbraced_ctrl = 1
						pending_unbraced_tabs = ntabs
						pending_unbraced_kind = "for"
						pending_unbraced_line = NR
						pending_unbraced_is_if = 0
					} else if (t ~ /^while \(.*\)$/) {
						pending_unbraced_ctrl = 1
						pending_unbraced_tabs = ntabs
						pending_unbraced_kind = "while"
						pending_unbraced_line = NR
						pending_unbraced_is_if = 0
					}
				} else if (pending_unbraced_is_if && t ~ /;$/) {
					prev_unbraced_if_end = 1
					pending_unbraced_is_if = 0
				} else {
					pending_unbraced_is_if = 0
				}

				# Track control structures for §7.5 flat-switch exception
				if (t ~ /^switch \(/)
					func_has_switch = 1
				else if (t ~ /^(if|for|while|do)([^A-Za-z0-9_]|$)/)
					func_has_non_switch_ctrl = 1

				# Declaration inside for (...) header (§8.1)
				if (t ~ /^for \([ \t]*(const |volatile |unsigned |signed |short |long )*(int|char|short|long|size_t|ssize_t|ptrdiff_t|float|double|uint8_t|uint16_t|uint32_t|uint64_t|int8_t|int16_t|int32_t|int64_t|struct [A-Za-z_][A-Za-z0-9_]*)[ \t*]+[A-Za-z_]/)
					emit_err(NR, "8.1", "do not declare variables in for loop headers")

				# Mutable function-local static variable (§8.5)
				if (t ~ /^static[ \t]+/ && !has_word(t, "const"))
					emit_err(NR, "8.5", "do not hide mutable state in function-local static variables")

				# Local variable declarations vs statements (§8.1, §8.3, §8.4, §7.5)
				if (!in_data_init && is_local_decl(t)) {
					ndecls = count_declarators(t)
					func_locals += ndecls

					if (old_depth == 1) {
						if (!func_decl_zone)
							emit_warn(NR, "8.1", "place all local variable declarations at the top of the block before statements")
						func_saw_decl = 1
						func_prev_was_decl = 1
					}

					# §8.3: function call in initializer
					if (t ~ /=/) {
						rhs = t
						sub(/^[^=]*=/, "", rhs)
						tmp = rhs
						gsub(/sizeof[ \t]*\(/, "((", tmp)
						if (tmp ~ /[A-Za-z_][A-Za-z0-9_]*\(/)
							emit_warn(NR, "8.3", "do not call functions in variable declaration initializers")
					}

					# §8.4: multiple pointer locals on one line
					if (ndecls > 1 && t ~ /\*/)
						emit_warn(NR, "8.4", "pointer locals should be declared one per line")

					# §13.2: placeholder variable names
					d_lhs = t
					sub(/=.*$/, "", d_lhs)
					sub(/;[ \t]*$/, "", d_lhs)
					if (match(d_lhs, /(^|[^A-Za-z0-9_])(foo|bar|baz|qux|tmp1|tmp2|tmp3)([^A-Za-z0-9_]|$)/))
						emit_warn(NR, "13.2", "forbidden placeholder variable name")
				} else if (t ~ /=[ \t]*\{/ && old_depth == 1 && is_type_starter(t)) {
					# Multi-line local array/struct initializer
					func_locals++
					if (func_decl_zone) {
						func_saw_decl = 1
						func_prev_was_decl = 1
					}
					if (open_braces > close_braces) {
						in_data_init = 1
						data_init_depth = old_depth + open_braces - close_braces
					}
				} else if (!in_data_init) {
					if (old_depth == 1 && func_decl_zone && func_saw_decl && func_prev_was_decl && !(t ~ /^\}/)) {
						emit_warn(NR, "8.1", "separate local variable declarations from statements with one blank line")
						func_decl_zone = 0
					}
					if (old_depth == 1 && !(t ~ /^case /) && t != "default:" && !(t ~ /^[A-Za-z_][A-Za-z0-9_]*:$/))
						func_decl_zone = 0
					func_prev_was_decl = 0
				}

				# Track va_start / va_end (§7.9)
				if (t ~ /(^|[^A-Za-z0-9_])va_start\(/)
					func_va_starts++
				if (t ~ /(^|[^A-Za-z0-9_])va_end\(/)
					func_va_ends++

				# Switch tracking (§10.1, §10.2, §17.7)
				if (t ~ /^switch \(.*\) \{$/) {
					sw_depth++
					sw_brace_depth[sw_depth] = old_depth + open_braces - close_braces
					sw_tabs[sw_depth] = ntabs
					sw_line[sw_depth] = NR
					sw_has_default[sw_depth] = 0
					sw_in_case[sw_depth] = 0
					sw_case_line[sw_depth] = 0
					sw_case_has_stmt[sw_depth] = 0
					sw_case_term[sw_depth] = 0
					sw_is_getopt[sw_depth] = prev_was_getopt_loop
					sw_last_opt[sw_depth] = ""
					prev_was_getopt_loop = 0
				} else if (sw_depth > 0 && old_depth == sw_brace_depth[sw_depth]) {
					if (t ~ /^case[ \t]+.*:$/ || t == "default:") {
						if (ntabs != sw_tabs[sw_depth])
							emit_err(NR, "10.1", "align case/default label in the same column as switch")
						if (sw_in_case[sw_depth] && sw_case_has_stmt[sw_depth] && !sw_case_term[sw_depth])
							emit_warn(sw_case_line[sw_depth], "10.2", "non-empty case branch falls through without break/return/goto/exit")
						if (t == "default:") {
							sw_has_default[sw_depth] = 1
						} else if (match(raw, /case[ \t]+'[A-Za-z0-9]':/)) {
							cstr = substr(raw, RSTART, RLENGTH)
							sub(/^case[ \t]+'/, "", cstr)
							sub(/':$/, "", cstr)
							check_switch_case_order(NR, cstr)
						}
						sw_in_case[sw_depth] = 1
						sw_case_line[sw_depth] = NR
						sw_case_has_stmt[sw_depth] = 0
						sw_case_term[sw_depth] = 0
					} else if (t == "}") {
						if (!sw_has_default[sw_depth])
							emit_err(sw_line[sw_depth], "10.2", "switch statement missing default: branch")
						sw_depth--
					} else if (sw_in_case[sw_depth]) {
						sw_case_has_stmt[sw_depth] = 1
						if (t ~ /^(break;|continue;|return([^A-Za-z0-9_]|$)|goto[ \t]+|(exit|_exit|err|errx|verr|verrx|abort|usage)\()/)
							sw_case_term[sw_depth] = 1
					}
				} else if (sw_depth > 0 && old_depth < sw_brace_depth[sw_depth]) {
					if (!sw_has_default[sw_depth])
						emit_err(sw_line[sw_depth], "10.2", "switch statement missing default: branch")
					sw_depth--
				}

				# goto labels (§13.1, §13.7, §17.2)
				if (t ~ /^[A-Za-z_][A-Za-z0-9_]*:$/ && t != "default:") {
					lbl = t
					sub(/:$/, "", lbl)
					if (ntabs > 0 || nspaces > 0)
						emit_err(NR, "17.2", "place goto label '" lbl ":' at column 0")
					if (lbl ~ /[0-9]+$/)
						emit_err(NR, "13.7", "do not number goto label '" lbl "'; name after cleanup action")
					else if (lbl !~ /^[a-z][a-z0-9_]*$/)
						emit_warn(NR, "13.1", "goto label '" lbl "' should use lowercase snake_case")
					func_labels[lbl] = NR
					func_prev_was_label = 1
				} else {
					if (match(t, /(^|[^A-Za-z0-9_])goto[ \t]+[A-Za-z_][A-Za-z0-9_]*;/)) {
						gt = substr(t, RSTART, RLENGTH)
						sub(/^.*goto[ \t]+/, "", gt)
						sub(/;$/, "", gt)
						if (gt in func_labels)
							emit_err(NR, "17.2", "backward goto to '" gt "' is forbidden; use forward-only goto")
					}
					func_last_stmt = t
					func_last_stmt_line = NR
					func_last_stmt_tabs = ntabs
					func_last_stmt_after_label = func_prev_was_label
					func_prev_was_label = 0
				}
			}
		}
	}

	# Update brace depth and close nested states
	brace_depth = old_depth + open_braces - close_braces
	if (brace_depth < 0)
		brace_depth = 0

	if (in_struct && brace_depth < struct_depth)
		in_struct = 0
	if (in_enum && brace_depth < enum_depth)
		in_enum = 0
	if (in_data_init && brace_depth < data_init_depth)
		in_data_init = 0

	if (old_depth == 0 && !in_func && !(t ~ /^$/)) {
		if (t != "{")
			prev_was_func_end = 0
	}

	prev_line_blank = 0
	prev_nonblank_line = NR
	prev_nonblank_code = t
	prev_nonblank_raw = raw
	prev_nonblank_tabs = ntabs
	prev_ended_str = (t ~ /""$/) ? 1 : 0
}

END {
	if (in_macro)
		check_macro_finish(NR)

	if (missing_nl && NR > 0)
		emit_err(NR, "5.4", "missing trailing newline at end of file")

	if (errors > 0 || (strict && warnings > 0))
		exit 1
	exit 0
}
