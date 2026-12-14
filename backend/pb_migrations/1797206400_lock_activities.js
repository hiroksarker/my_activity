/// <reference path="../pb_data/types.d.ts" />
// Security: the `activities` collection had every API rule set to "" (anyone,
// even without signing in, could list, read, create, change and delete every
// record). It has no owner field and the app does not use it, so only
// superusers may reach it now. Add an owner relation and owner-only rules
// before opening it to users again.
migrate((app) => {
  const collection = app.findCollectionByNameOrId("activities")

  unmarshal({
    "listRule": null,
    "viewRule": null,
    "createRule": null,
    "updateRule": null,
    "deleteRule": null
  }, collection)

  return app.save(collection)
}, (app) => {
  // Down: deliberately does not restore the public rules.
  return null
})
