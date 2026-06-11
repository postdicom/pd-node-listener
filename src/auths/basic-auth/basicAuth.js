require("dotenv").config();

const basicAuth = require("basic-auth");

module.exports = (req, res, next) => {
    const credentials = basicAuth(req);
    const username = process.env.BASIC_AUTH_USER;
    const password = process.env.BASIC_AUTH_PASS;

    if (!username || !password) {
        return res.status(500).json({
            message: "Basic authentication credentials are not configured."
        });
    }

    if (!credentials || credentials.name !== username || credentials.pass !== password) {
        res.set("WWW-Authenticate", 'Basic realm="Secure Area"');
        return res.status(401).json({
            message: "Authentication failed."
        });
    }

    next();
};
