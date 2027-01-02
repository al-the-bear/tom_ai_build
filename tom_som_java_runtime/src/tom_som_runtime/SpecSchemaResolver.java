package tom_som_runtime;

import java.io.IOException;
import java.net.URI;
import java.net.URISyntaxException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;

/**
 * Finds the JSON Schemas of embedded sections — a port of the Dart {@code
 * SpecSchemaResolver}. It never reads from the network.
 *
 * <p>A {@code schema} value is resolved as follows:
 *
 * <ol>
 *   <li><b>A {@code $id}</b> (a value with a URI scheme of two or more letters,
 *       {@link #isSchemaId}) is looked up, the first match winning: in each of
 *       {@link #overrideDirs}, in order, the published layout {@code
 *       <dir>/<id>/<version>/<id>.schema.json} (the {@code $id}'s last three
 *       path segments name the file, {@link #overrideRelativePath}; the file
 *       matches only when its own {@code $id} is the one asked for); then in
 *       the bundled copies ({@link #bundled}), by {@code $id}. A {@code file:}
 *       URI is read from its file.
 *   <li><b>A path</b> is read relative to {@link #baseDir} (the DocSpecs schema
 *       file's folder; the current folder when none is given).
 * </ol>
 *
 * A {@code $ref} to another schema resolves through the same lookup.
 *
 * <p><b>Bundled copies.</b> The runtime ships the published schemas of the
 * release documents ({@link SpecBundledSchemas#SCHEMAS}: the dependency
 * changes, the todos, the change report, each version), so a document checks
 * without a workspace; an override folder holding a newer copy of a {@code
 * $id} wins over the bundled one. A caller may pass its own copies instead.
 */
public final class SpecSchemaResolver {
  private static final Pattern SCHEME = Pattern.compile("^[A-Za-z][A-Za-z0-9+.\\-]+:");

  /** The folders searched for a {@code $id} before the bundled copies, in order. */
  public final List<String> overrideDirs;

  /**
   * The folder a relative schema path is read from (the DocSpecs schema
   * file's folder); {@code null} reads it from the current folder.
   */
  public final String baseDir;

  /** The bundled copies, {@code $id} → JSON text; {@link SpecBundledSchemas#SCHEMAS} by default. */
  public final Map<String, String> bundled;

  private final Map<String, SpecResolvedSchema> cache = new HashMap<>();

  /**
   * A resolver of paths relative to the current folder, with no override
   * folder and the bundled copies.
   */
  public SpecSchemaResolver() {
    this(null, null, null);
  }

  /**
   * A resolver; {@code overrideDirs} {@code null} is none, {@code bundled}
   * {@code null} is the copies bundled with this runtime ({@link
   * SpecBundledSchemas#SCHEMAS}); pass an empty map for none.
   */
  public SpecSchemaResolver(List<String> overrideDirs, String baseDir, Map<String, String> bundled) {
    this.overrideDirs =
        overrideDirs == null
            ? Collections.emptyList()
            : Collections.unmodifiableList(new ArrayList<>(overrideDirs));
    this.baseDir = baseDir;
    this.bundled = bundled == null ? SpecBundledSchemas.SCHEMAS : bundled;
  }

  /**
   * Whether a {@code schema} value is a {@code $id}: a URI with a scheme of
   * two or more letters (so a Windows drive letter {@code C:} stays a path).
   */
  public static boolean isSchemaId(String value) {
    return SCHEME.matcher(value).find();
  }

  /**
   * The path below an override folder of the schema {@code id}: its last three
   * path segments, {@code <id>/<version>/<id>.schema.json}. {@code null} when
   * the {@code $id} does not end that way.
   */
  public static String overrideRelativePath(String id) {
    String path;
    try {
      path = new URI(withoutFragment(id)).getPath();
    } catch (URISyntaxException e) {
      return null;
    }
    if (path == null) {
      return null;
    }
    List<String> segments = new ArrayList<>();
    for (String s : path.split("/")) {
      if (!s.isEmpty()) {
        segments.add(s);
      }
    }
    if (segments.size() < 3) {
      return null;
    }
    List<String> last = segments.subList(segments.size() - 3, segments.size());
    if (!last.get(2).equals(last.get(0) + ".schema.json")) {
      return null;
    }
    return String.join("/", last);
  }

  /** {@code uri} without its fragment. */
  public static String withoutFragment(String uri) {
    int hash = uri.indexOf('#');
    return hash < 0 ? uri : uri.substring(0, hash);
  }

  /**
   * Resolves a {@code schema} value: a {@code $id} by {@link #lookupId}, a path
   * by reading the file. {@code null} when it is neither a readable path nor a
   * known {@code $id}.
   */
  public SpecResolvedSchema resolve(String schemaValue) {
    String value = schemaValue.trim();
    if (isSchemaId(value)) {
      String path = filePath(value);
      if (path != null) {
        return readFile(path, "path");
      }
      return lookupId(value);
    }
    String base = baseDir != null ? baseDir : Paths.get("").toAbsolutePath().toString();
    return readFile(value.startsWith("/") ? value : base + "/" + value, "path");
  }

  /** The file path of a {@code file:} URI; {@code null} for any other value. */
  static String filePath(String uri) {
    try {
      URI u = new URI(uri);
      if (!"file".equalsIgnoreCase(u.getScheme())) {
        return null;
      }
      return Paths.get(new URI("file", null, u.getPath(), null)).toString();
    } catch (URISyntaxException | IllegalArgumentException e) {
      return null;
    }
  }

  /** The {@code file:} URI of the absolute path {@code absolute}, as Dart's {@code Uri.file} writes it. */
  static String fileUri(String absolute) {
    String u = Paths.get(absolute).toUri().toString();
    if (u.startsWith("file:/") && !u.startsWith("file://")) {
      u = "file:///" + u.substring("file:/".length());
    }
    if (u.endsWith("/") && !absolute.endsWith("/")) {
      u = u.substring(0, u.length() - 1);
    }
    return u;
  }

  /**
   * The schema whose {@code $id} is {@code id} (a fragment is ignored), from the
   * override folders or the bundled copies; {@code null} when none holds it.
   */
  public SpecResolvedSchema lookupId(String id) {
    String key = withoutFragment(id);
    String cacheKey = "id:" + key;
    if (cache.containsKey(cacheKey)) {
      return cache.get(cacheKey);
    }
    SpecResolvedSchema found = lookupIdUncached(key);
    cache.put(cacheKey, found);
    return found;
  }

  private SpecResolvedSchema lookupIdUncached(String id) {
    String relative = overrideRelativePath(id);
    if (relative != null) {
      for (String dir : overrideDirs) {
        SpecResolvedSchema found = readFile(dir + "/" + relative, "override");
        Object schema = found == null ? null : found.schema;
        if (schema instanceof Map && ((Map<?, ?>) schema).get("$id") instanceof String) {
          if (withoutFragment((String) ((Map<?, ?>) schema).get("$id")).equals(id)) {
            return found;
          }
        }
      }
    }
    String text = bundled.get(id);
    if (text == null) {
      return null;
    }
    Object decoded = decode(text);
    if (decoded == null) {
      return null;
    }
    return new SpecResolvedSchema(decoded, id, "bundled", null);
  }

  /**
   * The schema in the file {@code path}, known by its {@code $id} when it has
   * one, else by the file's URI; {@code null} when the file is missing or no
   * JSON object or boolean.
   */
  public SpecResolvedSchema readFile(String path, String source) {
    Path file = Paths.get(path);
    String absolute = file.toAbsolutePath().toString();
    String key = "file:" + source + ":" + absolute;
    if (cache.containsKey(key)) {
      return cache.get(key);
    }
    SpecResolvedSchema result = null;
    try {
      if (Files.isRegularFile(file)) {
        Object decoded = decode(new String(Files.readAllBytes(file), StandardCharsets.UTF_8));
        if (decoded != null) {
          Object id = decoded instanceof Map ? ((Map<?, ?>) decoded).get("$id") : null;
          result =
              new SpecResolvedSchema(
                  decoded,
                  id instanceof String ? withoutFragment((String) id) : fileUri(absolute),
                  source,
                  absolute);
        }
      }
    } catch (IOException e) {
      result = null;
    }
    cache.put(key, result);
    return result;
  }

  /** {@link #readFile(String, String)} with the source {@code path}. */
  public SpecResolvedSchema readFile(String path) {
    return readFile(path, "path");
  }

  private static Object decode(String text) {
    try {
      Object decoded = Json.parse(text);
      if (decoded instanceof Map || decoded instanceof Boolean) {
        return decoded;
      }
    } catch (RuntimeException e) {
      return null;
    }
    return null;
  }
}
