require("dotenv").config();
const jwt = require('jsonwebtoken');

const payload = {
    userId: 12345,
    username: 'pdUser',
    role: 'admin'
};

const secretKey = process.env.JWT_SECRET;

const options = {
    expiresIn: '1h'
};

const token = jwt.sign(payload, secretKey, options);

console.log('------------------ Created Token ------------------');
console.log(token);
console.log('---------------------------------------------------');