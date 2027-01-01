// Minimal ordered JSON reader/writer for OpenCode's service.json.
// Windows PowerShell 5.1's ConvertFrom-Json rejects objects that contain keys differing only by case
// (OpenCode stores both NO_PROXY and no_proxy), so Netmend parses and rewrites the file itself while
// preserving key order, duplicate-case keys, unrelated values and the original formatting style.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace Netmend
{
    public class JsonPair
    {
        public string Key;
        public object Value;

        public JsonPair(string key, object value)
        {
            Key = key;
            Value = value;
        }
    }

    public class JsonObject
    {
        public List<JsonPair> Pairs = new List<JsonPair>();

        public JsonPair Find(string key, bool ignoreCase)
        {
            StringComparison cmp = ignoreCase ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal;
            for (int i = 0; i < Pairs.Count; i++)
            {
                if (string.Equals(Pairs[i].Key, key, cmp)) return Pairs[i];
            }
            return null;
        }
    }

    public class JsonNumber
    {
        public string Raw;

        public JsonNumber(string raw)
        {
            Raw = raw;
        }
    }

    public static class OpenCodeJson
    {
        public static object Parse(string text)
        {
            return new Parser(text ?? string.Empty).ParseDocument();
        }

        public static string Serialize(object value)
        {
            StringBuilder sb = new StringBuilder();
            WriteValue(sb, value, 0, true);
            sb.Append('\n');
            return sb.ToString();
        }

        public static string SerializeValue(object value)
        {
            StringBuilder sb = new StringBuilder();
            WriteValue(sb, value, 0, false);
            return sb.ToString();
        }

        private sealed class Parser
        {
            private readonly string s;
            private int i;

            public Parser(string text)
            {
                s = text;
                i = 0;
            }

            public object ParseDocument()
            {
                if (s.Length > 0 && s[0] == '\uFEFF') i = 1;
                SkipWs();
                if (i >= s.Length) throw Error("empty JSON document");
                object value = ParseValue(0);
                SkipWs();
                if (i != s.Length) throw Error("unexpected characters after the JSON value");
                return value;
            }

            private FormatException Error(string message)
            {
                return new FormatException(message + " at position " + i.ToString(CultureInfo.InvariantCulture));
            }

            private void SkipWs()
            {
                while (i < s.Length)
                {
                    char c = s[i];
                    if (c == ' ' || c == '\t' || c == '\r' || c == '\n') i++;
                    else break;
                }
            }

            private object ParseValue(int depth)
            {
                if (depth > 64) throw Error("JSON nesting is too deep");
                SkipWs();
                if (i >= s.Length) throw Error("unexpected end of JSON");
                char c = s[i];
                if (c == '{') return ParseObject(depth);
                if (c == '[') return ParseArray(depth);
                if (c == '"') return ParseString();
                if (c == 't') { ExpectLiteral("true"); return true; }
                if (c == 'f') { ExpectLiteral("false"); return false; }
                if (c == 'n') { ExpectLiteral("null"); return null; }
                if (c == '-' || (c >= '0' && c <= '9')) return ParseNumber();
                throw Error("unexpected character");
            }

            private void ExpectLiteral(string literal)
            {
                if (i + literal.Length > s.Length || string.CompareOrdinal(s, i, literal, 0, literal.Length) != 0)
                {
                    throw Error("invalid literal");
                }
                i += literal.Length;
            }

            private JsonObject ParseObject(int depth)
            {
                JsonObject obj = new JsonObject();
                i++; // {
                SkipWs();
                if (i < s.Length && s[i] == '}') { i++; return obj; }
                while (true)
                {
                    SkipWs();
                    if (i >= s.Length || s[i] != '"') throw Error("expected a property name");
                    string key = ParseString();
                    SkipWs();
                    if (i >= s.Length || s[i] != ':') throw Error("expected ':'");
                    i++;
                    object value = ParseValue(depth + 1);
                    obj.Pairs.Add(new JsonPair(key, value));
                    SkipWs();
                    if (i >= s.Length) throw Error("unterminated object");
                    if (s[i] == ',') { i++; continue; }
                    if (s[i] == '}') { i++; return obj; }
                    throw Error("expected ',' or '}'");
                }
            }

            private List<object> ParseArray(int depth)
            {
                List<object> list = new List<object>();
                i++; // [
                SkipWs();
                if (i < s.Length && s[i] == ']') { i++; return list; }
                while (true)
                {
                    list.Add(ParseValue(depth + 1));
                    SkipWs();
                    if (i >= s.Length) throw Error("unterminated array");
                    if (s[i] == ',') { i++; continue; }
                    if (s[i] == ']') { i++; return list; }
                    throw Error("expected ',' or ']'");
                }
            }

            private string ParseString()
            {
                StringBuilder sb = new StringBuilder();
                i++; // opening quote
                while (i < s.Length)
                {
                    char c = s[i++];
                    if (c == '"') return sb.ToString();
                    if (c == '\\')
                    {
                        if (i >= s.Length) throw Error("unterminated escape");
                        char e = s[i++];
                        switch (e)
                        {
                            case '"': sb.Append('"'); break;
                            case '\\': sb.Append('\\'); break;
                            case '/': sb.Append('/'); break;
                            case 'b': sb.Append('\b'); break;
                            case 'f': sb.Append('\f'); break;
                            case 'n': sb.Append('\n'); break;
                            case 'r': sb.Append('\r'); break;
                            case 't': sb.Append('\t'); break;
                            case 'u':
                                if (i + 4 > s.Length) throw Error("incomplete unicode escape");
                                int code = 0;
                                for (int k = 0; k < 4; k++)
                                {
                                    char h = s[i + k];
                                    int digit;
                                    if (h >= '0' && h <= '9') digit = h - '0';
                                    else if (h >= 'a' && h <= 'f') digit = h - 'a' + 10;
                                    else if (h >= 'A' && h <= 'F') digit = h - 'A' + 10;
                                    else throw Error("invalid unicode escape");
                                    code = (code << 4) | digit;
                                }
                                i += 4;
                                sb.Append((char)code);
                                break;
                            default:
                                throw Error("invalid escape sequence");
                        }
                    }
                    else if (c < 0x20)
                    {
                        throw Error("control character inside string");
                    }
                    else
                    {
                        sb.Append(c);
                    }
                }
                throw Error("unterminated string");
            }

            private JsonNumber ParseNumber()
            {
                int start = i;
                if (s[i] == '-') i++;
                if (i >= s.Length) throw Error("invalid number");
                if (s[i] == '0')
                {
                    i++;
                }
                else if (s[i] >= '1' && s[i] <= '9')
                {
                    while (i < s.Length && s[i] >= '0' && s[i] <= '9') i++;
                }
                else
                {
                    throw Error("invalid number");
                }
                if (i < s.Length && s[i] == '.')
                {
                    i++;
                    if (i >= s.Length || s[i] < '0' || s[i] > '9') throw Error("invalid number");
                    while (i < s.Length && s[i] >= '0' && s[i] <= '9') i++;
                }
                if (i < s.Length && (s[i] == 'e' || s[i] == 'E'))
                {
                    i++;
                    if (i < s.Length && (s[i] == '+' || s[i] == '-')) i++;
                    if (i >= s.Length || s[i] < '0' || s[i] > '9') throw Error("invalid number");
                    while (i < s.Length && s[i] >= '0' && s[i] <= '9') i++;
                }
                string raw = s.Substring(start, i - start);
                double parsed;
                if (!double.TryParse(raw, NumberStyles.Float, CultureInfo.InvariantCulture, out parsed) || double.IsNaN(parsed) || double.IsInfinity(parsed))
                {
                    throw Error("number is out of range");
                }
                return new JsonNumber(raw);
            }
        }

        private static void WriteValue(StringBuilder sb, object value, int level, bool pretty)
        {
            if (value == null) { sb.Append("null"); return; }
            string text = value as string;
            if (text != null) { WriteString(sb, text); return; }
            if (value is bool) { sb.Append(((bool)value) ? "true" : "false"); return; }
            JsonNumber number = value as JsonNumber;
            if (number != null) { sb.Append(number.Raw); return; }
            JsonObject obj = value as JsonObject;
            if (obj != null) { WriteObject(sb, obj, level, pretty); return; }
            List<object> list = value as List<object>;
            if (list != null) { WriteArray(sb, list, level, pretty); return; }
            throw new FormatException("unsupported JSON value type: " + value.GetType().FullName);
        }

        private static void WriteObject(StringBuilder sb, JsonObject obj, int level, bool pretty)
        {
            if (obj.Pairs.Count == 0) { sb.Append("{}"); return; }
            sb.Append('{');
            for (int k = 0; k < obj.Pairs.Count; k++)
            {
                if (k > 0) sb.Append(',');
                if (pretty)
                {
                    sb.Append('\n');
                    AppendIndent(sb, level + 1);
                }
                WriteString(sb, obj.Pairs[k].Key);
                sb.Append(pretty ? ": " : ":");
                WriteValue(sb, obj.Pairs[k].Value, level + 1, pretty);
            }
            if (pretty)
            {
                sb.Append('\n');
                AppendIndent(sb, level);
            }
            sb.Append('}');
        }

        private static void WriteArray(StringBuilder sb, List<object> list, int level, bool pretty)
        {
            if (list.Count == 0) { sb.Append("[]"); return; }
            sb.Append('[');
            for (int k = 0; k < list.Count; k++)
            {
                if (k > 0) sb.Append(',');
                if (pretty)
                {
                    sb.Append('\n');
                    AppendIndent(sb, level + 1);
                }
                WriteValue(sb, list[k], level + 1, pretty);
            }
            if (pretty)
            {
                sb.Append('\n');
                AppendIndent(sb, level);
            }
            sb.Append(']');
        }

        private static void AppendIndent(StringBuilder sb, int level)
        {
            sb.Append(' ', level * 2);
        }

        private static void WriteString(StringBuilder sb, string text)
        {
            sb.Append('"');
            for (int k = 0; k < text.Length; k++)
            {
                char c = text[k];
                switch (c)
                {
                    case '"': sb.Append("\\\""); break;
                    case '\\': sb.Append("\\\\"); break;
                    case '\b': sb.Append("\\b"); break;
                    case '\f': sb.Append("\\f"); break;
                    case '\n': sb.Append("\\n"); break;
                    case '\r': sb.Append("\\r"); break;
                    case '\t': sb.Append("\\t"); break;
                    default:
                        if (c < 0x20)
                        {
                            AppendUnicodeEscape(sb, c);
                        }
                        else if (char.IsHighSurrogate(c))
                        {
                            if (k + 1 < text.Length && char.IsLowSurrogate(text[k + 1]))
                            {
                                sb.Append(c);
                                sb.Append(text[k + 1]);
                                k++;
                            }
                            else
                            {
                                AppendUnicodeEscape(sb, c);
                            }
                        }
                        else if (char.IsLowSurrogate(c))
                        {
                            AppendUnicodeEscape(sb, c);
                        }
                        else
                        {
                            sb.Append(c);
                        }
                        break;
                }
            }
            sb.Append('"');
        }

        private static void AppendUnicodeEscape(StringBuilder sb, char c)
        {
            sb.Append("\\u");
            sb.Append(((int)c).ToString("x4", CultureInfo.InvariantCulture));
        }
    }
}
