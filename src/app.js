const path = require("path");
const express = require("express");
const bodyParser = require("body-parser");

const basicAuth = require("./auths/basic-auth/basicAuth");
const jwtAuth = require("./auths/jwt-auth/jwtAuth");
const folderRoute = require("./routes/folder/folderRoute");
const imageRoute = require("./routes/image/imageRoute");

const app = express();

app.use(bodyParser.json());
app.use(bodyParser.urlencoded({ extended: false }));

app.use((req, res, next) => {
    res.setHeader("Access-Control-Allow-Origin", "*");
    res.setHeader(
        "Access-Control-Allow-Headers",
        "Origin, X-Requested-With, Content-Type, Accept"
    );
    res.setHeader(
        "Access-Control-Allow-Methods",
        "GET, POST, PATCH, PUT, DELETE, OPTIONS"
    );
    next();
});

app.use("/api/folder", jwtAuth, folderRoute);
app.use("/api/image", basicAuth, imageRoute);

module.exports = app;