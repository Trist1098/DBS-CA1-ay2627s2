const router = require("express").Router();
const comments = require("../controllers/commentController");
const { verifyToken } = require("../middleware/auth");

router.use(verifyToken);
router.post(["/", "/create"], comments.create);
router.delete(["/delete", "/:id"], comments.remove);

module.exports = router;
