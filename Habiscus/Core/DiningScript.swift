/// Runs inside a loaded Michigan Dining page and returns menus as JSON text.
/// Arguments: slugs (array of hall slugs) and date (yyyy-MM-dd).
enum DiningScript {
    static let source = #"""
    const num = (s, re) => { const m = s.match(re); return m ? parseFloat(m[1].replace(/,/g, '')) : 0; };
    const clean = s => (s || '').replace(/\s+/g, ' ').trim();
    const read = doc => {
      const root = doc.querySelector('#mdining-items');
      if (!root) return null;
      return [...root.querySelectorAll('h3')].map(h => {
        let list = h.nextElementSibling;
        while (list && !list.querySelector('.item-name') && list.tagName !== 'H3') list = list.nextElementSibling;
        const items = [];
        if (list && list.tagName !== 'H3') for (const a of list.querySelectorAll('.item-name')) {
          const row = a.closest('li'), box = row.nextElementSibling && row.nextElementSibling.matches('.nutrition') ? row.nextElementSibling : row.querySelector('.nutrition');
          const table = box && box.querySelector('table.nutrition-facts');
          const t = table ? clean([...table.querySelectorAll('tr')].map(r => r.textContent).join(' ; ')) : '';
          const station = row.parentElement.closest('li');
          items.push({
            name: clean(a.textContent), station: clean(station && station.querySelector('h4') ? station.querySelector('h4').textContent : ''),
            serving: clean((t.match(/Serving Size\s*([^;]*)/) || [])[1]), hasFacts: /Calories\s*\d/.test(t),
            calories: num(t, /Calories\s*([\d.,]+)/), protein: num(t, /Protein\s*([\d.,]+)/), carbs: num(t, /Total Carbohydrate\s*([\d.,]+)/),
            fat: num(t, /Total Fat\s*([\d.,]+)/), satFat: num(t, /Saturated Fat\s*([\d.,]+)/), fiber: num(t, /Dietary Fiber\s*([\d.,]+)/),
            sugar: num(t, /Sugars\s*([\d.,]+)/), sodium: num(t, /Sodium\s*([\d.,]+)/),
            traits: [...row.querySelectorAll('.traits li')].map(x => clean(x.textContent)), allergens: box ? [...box.querySelectorAll('.allergens li')].map(x => clean(x.textContent)) : []
          });
        }
        return { name: clean(h.textContent), items };
      }).filter(m => m.items.length);
    };
    const out = await Promise.all(slugs.map(async slug => {
      try {
        const r = await fetch('/menus-locations/dining-halls/' + slug + '/?menuDate=' + date, { credentials: 'same-origin' });
        if (!r.ok) return { slug, error: 'status ' + r.status };
        const meals = read(new DOMParser().parseFromString(await r.text(), 'text/html'));
        return meals ? { slug, meals } : { slug, error: 'no menu section' };
      } catch (e) { return { slug, error: String(e) }; }
    }));
    return JSON.stringify(out);
    """#
}
