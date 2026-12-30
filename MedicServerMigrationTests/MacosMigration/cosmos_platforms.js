// Test DB (postdicom-globaltest / postdicom_main_1) - ConfigurationTG
// Step 1: 3 new platforms are created by cloning the existing MacOS-LIVE record (so every unknown field comes from it).
//         The existing record is edited manually to become nltest_osx-x64-net6 (do that BEFORE step 2; its Name must match).
// Step 2: links (UpgradePlatformUuid / MigratePlatformUuid). Run it separately, when the scenario needs it.
// Upload the Versions/<VERSION> folders to the CDN before running step 1.

// ===================== STEP 1 =====================
var VERSION = "2.0.0";
var CDN = "https://postdicom-cdn.azureedge.net/";
var BASE_ID = ObjectId("60cc674d2b3bdabe1792b079");
var col = db.getCollection("ConfigurationTG");

var now = new Date();
var ticks = now.getTime() * 10000 + 621355968000000000;
function stamp() {
    return {
        UtcTimestampTicks: NumberLong(ticks.toFixed(0)),
        UtcDateTime: now,
        LocalTimestamp: [NumberLong((ticks + 108000000000).toFixed(0)), 180]
    };
}
// C# Guid -> BinData subtype 3: first three groups are byte-reversed
function legacyGuid(g) {
    var p = g.split("-");
    function rev(s) { return s.match(/../g).reverse().join(""); }
    return HexData(3, rev(p[0]) + rev(p[1]) + rev(p[2]) + p[3] + p[4]);
}

var specs = [
    { name: "nltest_osx-arm64-net6", arch: "arm64", minOs: "",     setup: CDN + "CommonFiles/TEST/nltest_osx-arm64-net6/PostDICOM-MeDiC-arm64.pkg", guid: "1c98ccac-4345-4c13-98a3-c9b2a2392c55" },
    { name: "nltest_osx-x64",        arch: "x64",   minOs: "14.0", setup: "", guid: "9c1aee25-8a1d-4718-8c7a-5fd901dbd36a" },
    { name: "nltest_osx-arm64",      arch: "arm64", minOs: "14.0", setup: "", guid: "ba812856-25e4-43bf-83e6-6372c1cc4062" }
];

specs.forEach(function (s) {
    var fields = {
        "MedicPlatforms.Name": s.name,
        "MedicPlatforms.Description": s.name,
        "MedicPlatforms.SetupFilePath": s.setup,
        "MedicPlatforms.Version": VERSION,
        "MedicPlatforms.VersionPathPrefix": "CommonFiles/TEST/" + s.name + "/Versions",
        "MedicPlatforms.ProcessorArchitecture": s.arch,
        "MedicPlatforms.UpdatedTimeProperty": stamp()
    };
    if (s.minOs !== "") { fields["MedicPlatforms.MinimumOSVersion"] = s.minOs; }

    var doc = col.findOne({ _id: BASE_ID });
    var id = new ObjectId();
    doc._id = id;
    doc.MedicPlatforms._id = id;
    doc.MedicPlatforms.PlatformUuid = legacyGuid(s.guid);
    doc.MedicPlatforms.CreatedTimeProperty = stamp();
    Object.keys(fields).forEach(function (k) { doc.MedicPlatforms[k.replace("MedicPlatforms.", "")] = fields[k]; });
    col.insertOne(doc);
});

col.find({ "MedicPlatforms.Name": /^nltest_/ }, { "MedicPlatforms.Name": 1, "MedicPlatforms.PlatformUuid": 1, "MedicPlatforms.ProcessorArchitecture": 1, "MedicPlatforms.MinimumOSVersion": 1, "MedicPlatforms.SetupFilePath": 1, "MedicPlatforms.VersionPathPrefix": 1 });

// ===================== STEP 2 (run separately) =====================
// x64-net6 -> upgrade x64, migrate arm64-net6 | arm64-net6 -> upgrade arm64 | x64 -> migrate arm64
/*
var col = db.getCollection("ConfigurationTG");
function uuid(name) { return col.findOne({ "MedicPlatforms.Name": name }).MedicPlatforms.PlatformUuid; }
col.updateOne({ "MedicPlatforms.Name": "nltest_osx-x64-net6" },   { $set: { "MedicPlatforms.UpgradePlatformUuid": uuid("nltest_osx-x64"),   "MedicPlatforms.MigratePlatformUuid": uuid("nltest_osx-arm64-net6") } });
col.updateOne({ "MedicPlatforms.Name": "nltest_osx-arm64-net6" }, { $set: { "MedicPlatforms.UpgradePlatformUuid": uuid("nltest_osx-arm64") } });
col.updateOne({ "MedicPlatforms.Name": "nltest_osx-x64" },        { $set: { "MedicPlatforms.MigratePlatformUuid": uuid("nltest_osx-arm64") } });
*/
