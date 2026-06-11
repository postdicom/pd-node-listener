const express = require("express");

const router = express.Router();

router.post("/", (req, res) => {
    const dicomTagInfo = req.body.DicomTagInfo || req.query.DicomTagInfo;
    console.log(dicomTagInfo)

    if (!dicomTagInfo) {
        return res.status(400).json({
            message: "The dicomTagInfo could not be retrieved successfully."
        });
    }

    return res.status(200).json({
        message: "The dicomTagInfo could be retrieved successfully.",
        dicomTagInfo: {
            ...dicomTagInfo
        }
    });
});

module.exports = router;
