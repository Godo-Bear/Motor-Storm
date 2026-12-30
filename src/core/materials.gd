class_name Materials
extends RefCounted
## Factory for the handful of plain materials used by fallback art.


static func paint(color: Color, metallic: float = 0.25, roughness: float = 0.38) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material


static func glow(color: Color, energy: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = paint(color, 0.0, 0.5)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


## Soft round or cloudy sprite, generated once and shared by all particle materials.
static func puff_texture(cloudy: bool) -> ImageTexture:
	const SIZE: int = 64
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.frequency = 0.055
	noise.fractal_octaves = 3
	var image: Image = Image.create_empty(SIZE, SIZE, true, Image.FORMAT_RGBA8)
	for y: int in SIZE:
		for x: int in SIZE:
			var d: float = Vector2(x + 0.5 - SIZE * 0.5, y + 0.5 - SIZE * 0.5).length() / (SIZE * 0.5)
			var alpha: float = 1.0 - smoothstep(0.25, 1.0, d)
			if cloudy:
				var n: float = noise.get_noise_2d(x, y)
				alpha = (1.0 - smoothstep(0.35, 0.95, d + n * 0.45)) * (0.75 + n * 0.5)
			image.set_pixel(x, y, Color(1, 1, 1, clampf(alpha, 0.0, 1.0)))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
