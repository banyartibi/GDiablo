// How a serpent winds (plan item 105): how far to the side its body is at `z` after `way` cells. Every part of it follows the
// same track, as a snake's does; the head in front keeps nearly still. In both fx shaders, so that its eyes stay in its head.
float wind(float z, float way) {
	return sin(6.0 * (way - z) + TIME * 3.0) * mix(0.035, 0.15, smoothstep(-0.7, 0.1, z));
}
