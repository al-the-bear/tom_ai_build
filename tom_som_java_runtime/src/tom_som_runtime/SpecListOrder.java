package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * The positional numbering of a document's lists, shared by the operations
 * that remove, add or reorder list items ({@code deriveFields},
 * {@code backfill}).
 *
 * <p>A document of record is stored positionally: in its YAML a list item is
 * keyed by its section id, and reading it back numbers the items
 * {@code <list>-1 … <list>-n} in their order (SOM §12). In memory an item keeps
 * the path it was created at, so after items are removed or added the document
 * holds gaps ({@code …-LST-7} after {@code -4}), fresh paths
 * ({@code …-LST-12}) and a sequence counter above the item count, and its YAML
 * no longer reads back as itself. An operation whose result is written ends
 * with {@link #renumberLists}, so the result is the document the file holds.
 *
 * <p>The port of {@code spec_list_order.dart}. Not public: the operations use
 * it and report its renames.
 */
final class SpecListOrder {
  private SpecListOrder() {}

  private static final List<String> STORES =
      List.of("content", "forms", "headlines", "codeSpecs", "units", "changes");

  /**
   * The section id of the list item at {@code item}: its stored id, else the id
   * its position gives it under its list's {@code @SectionIdPattern}.
   */
  static String itemId(SpecReflection refl, SpecDocument doc, String item) {
    return SpecSetCheck.effectiveItemId(refl, doc, item);
  }

  /**
   * {@code path} after {@code renamed} (old item path → new item path): the
   * longest old item path it equals or lies beneath is replaced.
   */
  static String renamedPath(Map<String, String> renamed, String path) {
    String best = null;
    for (String old : renamed.keySet()) {
      if (path.equals(old) || path.startsWith(old + "/")) {
        if (best == null || old.length() > best.length()) {
          best = old;
        }
      }
    }
    return best == null ? path : renamed.get(best) + path.substring(best.length());
  }

  private static String rename(String key, Map<String, String> map) {
    if (map.isEmpty()) {
      return key;
    }
    String hit = map.get(key);
    if (hit != null) {
      return hit;
    }
    // The item a key lies beneath is one of its prefixes ending at a '/'.
    for (int at = key.indexOf('/'); at > 0; at = key.indexOf('/', at + 1)) {
      String to = map.get(key.substring(0, at));
      if (to != null) {
        return to + key.substring(at);
      }
    }
    return key;
  }

  private static int depth(String path) {
    return path.split("/", -1).length;
  }

  /**
   * Numbers every list of {@code doc} positionally — {@code <list>-1 … <list>-n},
   * its sequence counter {@code n} — in one pass over the document's stores,
   * every value beneath an item travelling with it. A list named in
   * {@code orders} (by its path as {@code doc} holds it now) takes the order
   * given, which must name each of its items once; an anonymous item whose
   * position changes keeps the id its old position gave it, stored (as
   * {@code SpecDocument.moveListItem} does). Inner lists go first, so an outer
   * rename carries their new paths.
   *
   * <p>Answers every item path that changed, old → new, composed over the
   * nesting; {@link #renamedPath} carries any path through it. Empty when
   * {@code doc} was positional already, and then {@code doc} is left as it is.
   */
  @SuppressWarnings("unchecked")
  static Map<String, String> renumberLists(
      SpecModel model, SpecDocument doc, Map<String, List<String>> orders) {
    if (orders == null) {
      orders = Collections.emptyMap();
    }
    Map<String, Object> json = doc.toJson();
    Map<String, Object> lists = (Map<String, Object>) json.get("lists");
    if (lists == null || lists.isEmpty()) {
      return new LinkedHashMap<>();
    }

    // Lists already positional, in their order, with an exact counter: nothing.
    List<String> keys = new ArrayList<>();
    for (Map.Entry<String, Object> e : lists.entrySet()) {
      if (!positional(e.getKey(), (Map<String, Object>) e.getValue(), orders.get(e.getKey()))) {
        keys.add(e.getKey());
      }
    }
    if (keys.isEmpty()) {
      return new LinkedHashMap<>();
    }

    // The ids an anonymous item must keep when its position changes, read
    // before anything moves.
    SpecReflection refl = new SpecReflection(model);
    Map<String, String> pins = new HashMap<>();
    for (Map.Entry<String, List<String>> e : orders.entrySet()) {
      List<String> items = doc.listItems(e.getKey());
      List<String> order = e.getValue();
      for (int i = 0; i < order.size(); i++) {
        String item = order.get(i);
        if (doc.itemSectionId(item) != null) {
          continue;
        }
        if (items.indexOf(item) != i) {
          pins.put(item, itemId(refl, doc, item));
        }
      }
    }

    // Inner lists first (deepest path first; the key breaks ties, so the pass
    // is the same in every runtime).
    keys.sort(
        (a, b) -> {
          int d = Integer.compare(depth(b), depth(a));
          return d != 0 ? d : a.compareTo(b);
        });
    List<Map<String, String>> steps = new ArrayList<>();
    Map<String, Object> current = json;
    for (String list : keys) {
      Map<String, Object> spec =
          (Map<String, Object>) ((Map<String, Object>) current.get("lists")).get(list);
      List<String> items = new ArrayList<>();
      for (Object i : (List<Object>) spec.get("items")) {
        items.add(i.toString());
      }
      List<String> order = orders.containsKey(list) ? orders.get(list) : items;
      Map<String, String> map = new LinkedHashMap<>();
      for (int i = 0; i < order.size(); i++) {
        String to = list + "-" + (i + 1);
        if (!order.get(i).equals(to)) {
          map.put(order.get(i), to);
        }
      }
      Map<String, Object> storedIds = new LinkedHashMap<>();
      Object rawIds = spec.get("ids");
      if (rawIds instanceof Map) {
        storedIds.putAll((Map<String, Object>) rawIds);
      }
      for (String item : order) {
        String pin = pins.get(item);
        if (pin != null && storedIds.get(item) == null) {
          storedIds.put(item, pin);
        }
      }
      Map<String, Object> next = new LinkedHashMap<>(current);
      for (String store : STORES) {
        Object m = current.get(store);
        if (!(m instanceof Map) || map.isEmpty()) {
          continue;
        }
        Map<String, Object> renamed = new LinkedHashMap<>();
        for (Map.Entry<String, Object> e : ((Map<String, Object>) m).entrySet()) {
          renamed.put(rename(e.getKey(), map), e.getValue());
        }
        next.put(store, renamed);
      }
      Map<String, Object> newLists = new LinkedHashMap<>();
      for (Map.Entry<String, Object> e : ((Map<String, Object>) current.get("lists")).entrySet()) {
        String key = e.getKey();
        Map<String, Object> other = new LinkedHashMap<>((Map<String, Object>) e.getValue());
        if (key.equals(list)) {
          other.put("seq", order.size());
          List<Object> newItems = new ArrayList<>();
          for (String i : order) {
            newItems.add(rename(i, map));
          }
          other.put("items", newItems);
          if (!storedIds.isEmpty()) {
            Map<String, Object> ids = new LinkedHashMap<>();
            for (String i : order) {
              Object id = storedIds.get(i);
              if (id != null) {
                ids.put(rename(i, map), id);
              }
            }
            other.put("ids", ids);
          }
        } else if (!map.isEmpty()) {
          List<Object> newItems = new ArrayList<>();
          for (Object i : (List<Object>) other.get("items")) {
            newItems.add(rename(i.toString(), map));
          }
          other.put("items", newItems);
          Object oIds = other.get("ids");
          if (oIds instanceof Map) {
            Map<String, Object> ids = new LinkedHashMap<>();
            for (Map.Entry<String, Object> x : ((Map<String, Object>) oIds).entrySet()) {
              ids.put(rename(x.getKey(), map), x.getValue());
            }
            other.put("ids", ids);
          }
        }
        newLists.put(map.isEmpty() ? key : rename(key, map), other);
      }
      next.put("lists", newLists);
      current = next;
      if (!map.isEmpty()) {
        steps.add(map);
      }
    }
    doc.loadJson(current);

    // Every item path that moved, composed over the steps.
    Map<String, String> renamed = new LinkedHashMap<>();
    for (Object value : lists.values()) {
      for (Object raw : (List<Object>) ((Map<String, Object>) value).get("items")) {
        String item = raw.toString();
        String now = item;
        for (Map<String, String> step : steps) {
          now = rename(now, step);
        }
        if (!now.equals(item)) {
          renamed.put(item, now);
        }
      }
    }
    return renamed;
  }

  @SuppressWarnings("unchecked")
  private static boolean positional(String list, Map<String, Object> spec, List<String> order) {
    List<Object> items = (List<Object>) spec.get("items");
    if (order != null) {
      for (int i = 0; i < order.size(); i++) {
        if (i >= items.size() || !order.get(i).equals(items.get(i).toString())) {
          return false;
        }
      }
    }
    for (int i = 0; i < items.size(); i++) {
      if (!items.get(i).toString().equals(list + "-" + (i + 1))) {
        return false;
      }
    }
    Object seq = spec.get("seq");
    return seq instanceof Number && ((Number) seq).intValue() == items.size();
  }
}
