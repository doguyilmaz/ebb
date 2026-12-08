package apps

import (
	"container/list"
	"sync"
)

// bundleInfoCache holds only the latest metadata for a path, with a fixed bound
// across removed apps and repeated updates in a long-running engine.
type bundleInfoCache struct {
	mu       sync.Mutex
	capacity int
	entries  map[string]*list.Element
	recent   *list.List
}

type cachedBundleInfo struct {
	key   cacheKey
	value info
}

func newBundleInfoCache(capacity int) *bundleInfoCache {
	return &bundleInfoCache{capacity: max(1, capacity), entries: make(map[string]*list.Element), recent: list.New()}
}

func (c *bundleInfoCache) load(key cacheKey) (info, bool) {
	c.mu.Lock()
	defer c.mu.Unlock()
	element, ok := c.entries[key.path]
	if !ok || element.Value.(cachedBundleInfo).key != key {
		return info{}, false
	}
	c.recent.MoveToFront(element)
	return element.Value.(cachedBundleInfo).value, true
}

func (c *bundleInfoCache) store(key cacheKey, value info) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if element, ok := c.entries[key.path]; ok {
		element.Value = cachedBundleInfo{key: key, value: value}
		c.recent.MoveToFront(element)
		return
	}
	c.entries[key.path] = c.recent.PushFront(cachedBundleInfo{key: key, value: value})
	if c.recent.Len() > c.capacity {
		oldest := c.recent.Back()
		delete(c.entries, oldest.Value.(cachedBundleInfo).key.path)
		c.recent.Remove(oldest)
	}
}
