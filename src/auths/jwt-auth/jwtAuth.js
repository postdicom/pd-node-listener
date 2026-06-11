require("dotenv").config();

const jwt = require("jsonwebtoken");

module.exports = (req, res, next) => {
    const authHeader = req.headers.authorization;
    const token = authHeader && authHeader.startsWith("Bearer ")
        ? authHeader.split(" ")[1]
        : null;

    if (!token) {
        return res.status(401).json({
            message: "Authorization token is required."
        });
    }

    const secret = process.env.JWT_SECRET;

    if (!secret) {
        return res.status(500).json({
            message: "JWT secret is not configured."
        });
    }

    try {
        const decodedToken = jwt.verify(token, secret);
        req.userData = decodedToken;
        next();
    } catch (error) {
        return res.status(401).json({
            message: "Authentication failed."
        });
    }
};
