const express = require("express");

const router = express.Router();

router.post("/", (req, res) => {
    const folder = req.body.Folder || req.query.Folder;
    console.log(folder)

    if (!folder) {
        return res.status(400).json({
            message: "The folder could not be retrieved successfully."
        });
    }

    return res.status(200).json({
        message: "The folder could be retrieved successfully.",
        folder: {
            ...folder
        }
    });
});

module.exports = router;
